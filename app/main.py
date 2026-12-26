"""A small task API. The pipeline around it is the point of this project."""

import os
from itertools import count

from flask import Flask, jsonify, request


def create_app():
    app = Flask(__name__)
    tasks = {}
    ids = count(1)

    @app.get("/health")
    def health():
        # FAIL_HEALTH lets the tests release a deliberately broken version.
        if os.environ.get("FAIL_HEALTH") == "true":
            return jsonify(status="broken"), 503
        return jsonify(status="ok")

    @app.get("/version")
    def version():
        return jsonify(version=os.environ.get("APP_VERSION", "dev"))

    @app.get("/tasks")
    def list_tasks():
        return jsonify(list(tasks.values()))

    @app.post("/tasks")
    def add_task():
        body = request.get_json(silent=True)
        title = body.get("title") if isinstance(body, dict) else None
        if not isinstance(title, str) or not title.strip():
            return jsonify(error="title is required"), 400
        task = {"id": next(ids), "title": title.strip()}
        tasks[task["id"]] = task
        return jsonify(task), 201

    return app
