"""Exercise the real HTTP request flow; remove the test task afterward."""
import json
import sys
import urllib.error
import urllib.request

base = sys.argv[1].rstrip('/')


def request(path, method='GET', body=None, expected=200):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(base + path, data=data, method=method,
                                 headers={'Content-Type': 'application/json'})
    try:
        response = urllib.request.urlopen(req, timeout=10)
    except urllib.error.HTTPError as exc:
        response = exc
    with response:
        content = response.read()
        assert response.status == expected, (path, response.status, content[:300])
        return json.loads(content) if content.startswith(b'{') else content.decode()


assert 'DevOps Task Lab' in request('/')
assert request('/health')['database'] == 'ok'
task = request('/api/tasks', 'POST', {'title': 'temporary deployment smoke check'}, 201)
try:
    request('/api/tasks/' + str(task['id']), 'PATCH', {'done': True})
    items = request('/api/tasks')['tasks']
    assert any(item['id'] == task['id'] and item['done'] == 1 for item in items)
    request('/api/tasks', 'POST', {'title': ''}, 400)
    request('/missing-route', expected=404)
finally:
    request('/api/tasks/' + str(task['id']), 'DELETE')
assert all(item['id'] != task['id'] for item in request('/api/tasks')['tasks'])
print('PASS: page, database health, add, complete, list, remove, invalid input, missing route; test task cleaned up.')
