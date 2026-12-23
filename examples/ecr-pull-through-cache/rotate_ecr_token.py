"""Write a fresh ECR token into Sourcegraph's global DOCKER_AUTH_CONFIG executor secrets.

Executor secrets are write-only, so this replaces the whole secret: add any
other registries' credentials to the auths below.
"""

import json
import os
import urllib.request

import boto3

SECRET_KEY = "DOCKER_AUTH_CONFIG"
SCOPES = ("BATCHES", "CODEINTEL")

LIST_SECRETS = """
query ($scope: ExecutorSecretScope!) {
  executorSecrets(scope: $scope, first: 100) { nodes { id key namespace { id } } }
}"""
CREATE_SECRET = """
mutation ($scope: ExecutorSecretScope!, $key: String!, $value: String!) {
  createExecutorSecret(scope: $scope, key: $key, value: $value) { id }
}"""
UPDATE_SECRET = """
mutation ($scope: ExecutorSecretScope!, $id: ID!, $value: String!) {
  updateExecutorSecret(scope: $scope, id: $id, value: $value) { id }
}"""


def graphql(access_token: str, query: str, variables: dict) -> dict:
    request = urllib.request.Request(
        os.environ["SOURCEGRAPH_URL"].rstrip("/") + "/.api/graphql",
        data=json.dumps({"query": query, "variables": variables}).encode(),
        headers={"Authorization": f"token {access_token}", "Content-Type": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=20) as response:
        body = json.load(response)
    if body.get("errors"):
        raise RuntimeError(body["errors"])
    return body["data"]


def handler(event, context):
    authorization = boto3.client("ecr").get_authorization_token()["authorizationData"][0]
    registry = authorization["proxyEndpoint"].removeprefix("https://")
    # authorizationToken is already base64("AWS:<password>"), the format Docker expects.
    value = json.dumps({"auths": {registry: {"auth": authorization["authorizationToken"]}}})

    access_token = (
        boto3.client("secretsmanager")
        .get_secret_value(SecretId=os.environ["SOURCEGRAPH_TOKEN_SECRET_ARN"])["SecretString"]
        .strip()
    )

    for scope in SCOPES:
        secrets = graphql(access_token, LIST_SECRETS, {"scope": scope})["executorSecrets"]["nodes"]
        existing = next(
            (secret for secret in secrets if secret["key"] == SECRET_KEY and secret["namespace"] is None),
            None,
        )
        if existing:
            graphql(access_token, UPDATE_SECRET, {"scope": scope, "id": existing["id"], "value": value})
        else:
            graphql(access_token, CREATE_SECRET, {"scope": scope, "key": SECRET_KEY, "value": value})
        print(f"Updated {scope} {SECRET_KEY} for {registry}, token expires {authorization['expiresAt']}")
