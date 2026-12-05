import os

# The app reads DATABASE_URL when it is imported. These tests never open a
# connection (startup isn't run), so any well-formed URL will do.
os.environ.setdefault("DATABASE_URL", "postgresql://test@localhost:5432/test")
