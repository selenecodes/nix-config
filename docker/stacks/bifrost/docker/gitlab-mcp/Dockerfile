FROM node:26.15.1-bookworm-slim@sha256:91800df00693b328158b9ed5ed77eb28d63afdba500fed37789eed57dc17e214 AS node
FROM python:3.15.3-slim-bookworm@sha256:d774b04182cb28e408cc2857045ca7de23fcd4e813e901ea7c7038c0f43c8017

COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/npm
# Node 26 needs libatomic1, which the Python image does not include.
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates libatomic1 \
    && rm -rf /var/lib/apt/lists/*
# Lockfiles pin the full dependency tree; this container holds the GitLab credentials.
COPY docker/gitlab-mcp/package.json docker/gitlab-mcp/package-lock.json /opt/supergateway/
RUN npm ci --prefix /opt/supergateway --omit=dev --ignore-scripts --no-audit --no-fund \
    && ln -s /opt/supergateway/node_modules/.bin/supergateway /usr/local/bin/supergateway
COPY docker/gitlab-mcp/requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir --require-hashes -r /app/requirements.txt
COPY docker/gitlab-mcp/bridge.py /app/gitlab-mcp-bridge.py
COPY docker/gitlab-mcp/entrypoint.sh /usr/local/bin/gitlab-mcp-start
RUN chmod 755 /usr/local/bin/gitlab-mcp-start

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
ENTRYPOINT ["/usr/local/bin/gitlab-mcp-start"]
CMD ["supergateway", "--stdio", "python /app/gitlab-mcp-bridge.py", "--outputTransport", "streamableHttp", "--stateful", "--host", "0.0.0.0", "--port", "8000", "--streamableHttpPath", "/mcp", "--healthEndpoint", "/healthz", "--logLevel", "none"]
EXPOSE 8000
