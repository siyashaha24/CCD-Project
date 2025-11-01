from flask import Flask, request, jsonify
import boto3
import os

app = Flask(__name__)
REGION = os.environ.get("AWS_REGION", "us-east-1")
SNS_TOPIC_ARN = os.environ.get("SNS_TOPIC_ARN", "")  # set via Terraform/App Runner env or IAM role
sns = boto3.client('sns', region_name=REGION)

@app.route('/health', methods=['GET'])
def health():
    return jsonify({"status":"ok"}), 200

@app.route('/notify', methods=['POST'])
def notify():
    j = request.json or {}
    title = j.get('title', 'New Post')
    post_id = j.get('post_id', '')
    sentiment = j.get('sentiment', '')
    message = f"New blog posted: {title}\nPost ID: {post_id}\nSentiment: {sentiment}"
    if SNS_TOPIC_ARN:
        try:
            sns.publish(TopicArn=SNS_TOPIC_ARN, Message=message, Subject="New Blog Post")
            return jsonify({"status":"sent"}), 200
        except Exception as e:
            app.logger.error("SNS publish failed: %s", e)
            return jsonify({"status":"failed", "error": str(e)}), 500
    else:
        # fallback: just return the message
        app.logger.warning("No SNS topic configured.")
        return jsonify({"status":"no-topic", "message": message}), 200

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=8080)
