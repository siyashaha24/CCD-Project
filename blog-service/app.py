from flask import Flask, request, jsonify
import os
import uuid
import boto3
import requests
from datetime import datetime

app = Flask(__name__)
DDB_TABLE = os.environ.get("DDB_TABLE", "ai_blog_posts")
REGION = os.environ.get("AWS_REGION", "us-east-1")
SENTIMENT_SVC_URL = os.environ.get("SENTIMENT_SVC_URL", "")  # e.g. https://sentiment-xxxx.awsapprunner...
NOTIFY_SVC_URL = os.environ.get("NOTIFY_SVC_URL", "")

ddb = boto3.resource('dynamodb', region_name=REGION)
table = ddb.Table(DDB_TABLE)

@app.route('/health', methods=['GET'])
def health():
    return jsonify({"status": "ok"}), 200

@app.route('/post', methods=['POST'])
def create_post():
    data = request.json or {}
    title = data.get('title', 'Untitled')
    body = data.get('body', '')
    post_id = str(uuid.uuid4())
    created_at = datetime.utcnow().isoformat() + "Z"

    sentiment = "UNKNOWN"
    # Call sentiment service if configured
    if SENTIMENT_SVC_URL:
        try:
            r = requests.post(f"{SENTIMENT_SVC_URL.rstrip('/')}/analyze", json={"text": body}, timeout=5)
            if r.status_code == 200:
                sentiment = r.json().get('sentiment', 'UNKNOWN')
        except Exception as e:
            app.logger.warning("Sentiment service call failed: %s", e)

    item = {
        "post_id": post_id,
        "title": title,
        "body": body,
        "sentiment": sentiment,
        "created_at": created_at
    }

    table.put_item(Item=item)

    # Notify via notify service (best-effort)
    if NOTIFY_SVC_URL:
        try:
            requests.post(f"{NOTIFY_SVC_URL.rstrip('/')}/notify", json={
                "post_id": post_id,
                "title": title,
                "sentiment": sentiment
            }, timeout=3)
        except Exception as e:
            app.logger.warning("Notify service call failed: %s", e)

    return jsonify(item), 201

@app.route('/posts', methods=['GET'])
def list_posts():
    resp = table.scan(Limit=100)
    return jsonify(resp.get('Items', [])), 200

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=8080)
