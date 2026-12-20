# Our Grafana: the official image plus our settings baked in, so every task
# starts identical and nothing is clicked together by hand ("dashboards as code").
#   provisioning/  -> the CloudWatch data source + where to find dashboards
#   dashboards/    -> dashboard JSON files, changed through PRs like any code
# Users, sessions and UI changes live in the RDS database, not in the container.
FROM grafana/grafana-oss:13.0.2

COPY provisioning/ /etc/grafana/provisioning/
COPY dashboards/ /etc/grafana/dashboards/
