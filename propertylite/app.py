import os
from flask import Flask, jsonify, request
import boto3

app = Flask(__name__)
table = boto3.resource("dynamodb").Table(os.environ["PROPERTIES_TABLE"])

def load_properties():
    response = table.scan()
    rows = response["Items"]

    while response.get("LastEvaluatedKey"):
        response = table.scan(ExclusiveStartKey=response["LastEvaluatedKey"])
        rows.extend(response["Items"])

    return rows

@app.route("/health")
def health():
    return jsonify(status="ok", version="1.1")

@app.route("/properties")
def list_properties():
    city = request.args.get("city")
    rows = load_properties()
    if city:
        rows = [r for r in rows if r.get("L_City", "").lower() == city.lower()]
    return jsonify(rows[:50])

@app.route("/properties/<listing_id>")
def get_property(listing_id):
    item = table.get_item(Key={"L_ListingID": listing_id}).get("Item")
    if item is None:
        return jsonify(error="not found"), 404
    return jsonify(item)

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)