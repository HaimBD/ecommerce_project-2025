import os
import json
from datetime import datetime
from typing import Dict, Any
from functools import wraps

from flask import Flask, request, jsonify, session
import boto3
from botocore.config import Config
from sqlalchemy import create_engine, text
from sqlalchemy.exc import SQLAlchemyError

# Optional OpenSearch deps
try:
    from opensearchpy import OpenSearch, RequestsHttpConnection
    from requests_aws4auth import AWS4Auth
    HAVE_OPENSEARCH = True
except Exception:
    HAVE_OPENSEARCH = False
    OpenSearch = None
    RequestsHttpConnection = None
    AWS4Auth = None

app = Flask(__name__)

# -------------------- App config --------------------
AWS_REGION = os.getenv("AWS_REGION", "us-east-1")
KINESIS_STREAM = os.getenv("KINESIS_STREAM", "orders-events")

DB_HOST = os.getenv("DB_HOST", "ecommerce-postgres.cuj0eeek486n.us-east-1.rds.amazonaws.com")
DB_PORT = os.getenv("DB_PORT", "5432")
DB_USER = os.getenv("DB_USER", "postgres")
DB_PASS = os.getenv("DB_PASS", "qso1A-rRJ|Bc:id?NR.XCrM(?!m$")
DB_NAME = os.getenv("DB_NAME", "ordersdb")

OPENSEARCH_ENDPOINT = os.getenv("OPENSEARCH_ENDPOINT", "https://vpc-ecommerce-search-updaziqzltzwwp4pnofbo6ek7q.us-east-1.es.amazonaws.com")
OPENSEARCH_INDEX = os.getenv("OPENSEARCH_INDEX", "orders")
OPENSEARCH_SIGV4 = os.getenv("OPENSEARCH_SIGV4", "false").lower() == "true"

# -------------------- Session auth settings --------------------
# IMPORTANT: set FLASK_SECRET_KEY in production
app.secret_key = os.environ.get("FLASK_SECRET_KEY", "default-secret-key-for-dev-only")
app.config.update(
    SESSION_COOKIE_HTTPONLY=True,
    SESSION_COOKIE_SAMESITE="Lax",
    SESSION_COOKIE_SECURE=os.getenv("FLASK_SESSION_SECURE", "false").lower() == "true",
)

# Simple in-memory users (demo). Replace with DB/Cognito later.
USERS = {
    "user1": {"password": "pass1", "id": "u1"},
    "user2": {"password": "pass2", "id": "u2"},
}

def login_required(f):
    @wraps(f)
    def _wrap(*args, **kwargs):
        if "username" not in session:
            return jsonify({"error": "Authentication required"}), 401
        return f(*args, **kwargs)
    return _wrap

@app.post("/login")
def login():
    data = request.get_json(silent=True) or {}
    username = data.get("username")
    password = data.get("password")
    user = USERS.get(username)
    if not user or user["password"] != password:
        return jsonify({"error": "Invalid credentials."}), 401
    session["username"] = username
    session["user_id"] = user.get("id", username)
    return jsonify({"message": "Logged in successfully."})

@app.post("/logout")
@login_required
def logout():
    session.clear()
    return jsonify({"message": "Logged out successfully."})

# -------------------- AWS clients --------------------
boto_cfg = Config(retries={'max_attempts': 5, 'mode': 'standard'})
kinesis = boto3.client("kinesis", region_name=AWS_REGION, config=boto_cfg)

# -------------------- DB --------------------
def build_db_uri() -> str:
    if DB_HOST:
        return f"postgresql+psycopg2://{DB_USER}:{DB_PASS}@{DB_HOST}:{DB_PORT}/{DB_NAME}"
    return "sqlite:///./local.sqlite3"

engine = create_engine(build_db_uri(), pool_pre_ping=True, future=True)

with engine.begin() as conn:
    conn.execute(text("""
        CREATE TABLE IF NOT EXISTS order_ids (
            id VARCHAR(40) PRIMARY KEY,
            user_id VARCHAR(64) NOT NULL,
            amount NUMERIC(10,2) NOT NULL,
            currency VARCHAR(8) NOT NULL,
            status VARCHAR(24) NOT NULL,
            created_at TIMESTAMP NOT NULL
        )
    """))

# -------------------- OpenSearch (optional) --------------------
def get_opensearch():
    if not HAVE_OPENSEARCH or not OPENSEARCH_ENDPOINT:
        return None
    if OPENSEARCH_SIGV4:
        session_boto = boto3.Session(region_name=AWS_REGION)
        creds = session_boto.get_credentials()
        awsauth = AWS4Auth(creds.access_key, creds.secret_key, AWS_REGION, 'es', session_token=creds.token)
        return OpenSearch(
            hosts=[OPENSEARCH_ENDPOINT],
            http_auth=awsauth,
            use_ssl=True,
            verify_certs=True,
            connection_class=RequestsHttpConnection,
            timeout=30
        )
    return OpenSearch(hosts=[OPENSEARCH_ENDPOINT], timeout=30, http_compress=True)

os_client = get_opensearch()
if os_client is not None:
    try:
        if not os_client.indices.exists(OPENSEARCH_INDEX):
            os_client.indices.create(OPENSEARCH_INDEX, body={"settings": {"number_of_shards": 1, "number_of_replicas": 1}})
    except Exception as e:
        app.logger.warning(f"OpenSearch init failed: {e}")

# -------------------- Helpers --------------------
def publish_event(event: Dict[str, Any]) -> None:
    payload = json.dumps(event, default=str)
    kinesis.put_record(StreamName=KINESIS_STREAM, Data=payload, PartitionKey=event.get("user_id", "anon"))

# -------------------- Routes --------------------
@app.get("/health")
def health():
    return jsonify({"ok": True, "region": AWS_REGION, "user": session.get("user_id")})

@app.post("/orders")
@login_required
def create_order():
    body = request.get_json(force=True)
    order_id = body.get("id")
    amount = body.get("amount")
    currency = body.get("currency", "USD")
    status = "CREATED"
    now = datetime.utcnow()

    # Always take user from session (prevents spoofing)
    user_id = session["user_id"]

    if not order_id or amount is None:
        return jsonify({"error": "id and amount are required"}), 400

    try:
        with engine.begin() as conn:
            conn.execute(
                text("""INSERT INTO order_ids
                        (id, user_id, amount, currency, status, created_at)
                        VALUES (:id, :user_id, :amount, :currency, :status, :created_at)"""),
                {"id": order_id, "user_id": user_id, "amount": amount,
                 "currency": currency, "status": status, "created_at": now}
            )
    except SQLAlchemyError as e:
        return jsonify({"error": f"DB error: {str(e)}"}), 500

    doc = {"id": order_id, "user_id": user_id, "amount": amount,
           "currency": currency, "status": status, "created_at": now}

    if os_client is not None:
        try:
            os_client.index(index=OPENSEARCH_INDEX, id=order_id, body=doc, refresh=True)
        except Exception as e:
            app.logger.warning(f"OpenSearch index failed: {e}")

    try:
        publish_event({"type": "order.created", **doc})
    except Exception as e:
        app.logger.warning(f"Kinesis publish failed: {e}")

    return jsonify(doc), 201

@app.get("/orders/<oid>")
@login_required
def read_order(oid: str):
    try:
        with engine.begin() as conn:
            row = conn.execute(
                text("""SELECT id, user_id, amount, currency, status, created_at
                        FROM order_ids WHERE id=:id"""),
                {"id": oid}
            ).mappings().first()
    except SQLAlchemyError as e:
        return jsonify({"error": f"DB error: {str(e)}"}), 500

    if not row:
        return jsonify({"error": "not found"}), 404

    # Optional: ensure caller can only read their own orders
    if row["user_id"] != session.get("user_id"):
        return jsonify({"error": "forbidden"}), 403

    return jsonify(dict(row))

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "5000")))
