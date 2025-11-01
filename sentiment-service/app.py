from flask import Flask, request, jsonify
import boto3
import os

app = Flask(__name__)
REGION = os.environ.get("AWS_REGION", "us-east-1")
comprehend = boto3.client('comprehend', region_name=REGION)

@app.route('/health', methods=['GET'])
def health():
    return jsonify({"status":"ok"}), 200

@app.route('/analyze', methods=['POST'])
def analyze():
    j = request.json or {}
    text = j.get('text', '')
    if not text:
        return jsonify({"error": "no text provided"}), 400
    try:
        # Comprehend only accepts max size (5k chars per call). Truncate safely.
        truncated = text[:4500]
        resp = comprehend.detect_sentiment(Text=truncated, LanguageCode='en')
        sentiment = resp.get('Sentiment', 'UNKNOWN')
        sentiment_score = resp.get('SentimentScore', {})
        return jsonify({"sentiment": sentiment, "score": sentiment_score}), 200
    except Exception as e:
        app.logger.error("Comprehend error: %s", e)
        return jsonify({"sentiment":"ERROR", "error": str(e)}), 500

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=8080)
