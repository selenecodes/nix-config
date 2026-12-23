FROM docker.io/library/node:24.11.1-bookworm-slim@sha256:48abc13a19400ca3985071e287bd405a1d99306770eb81d61202fb6b65cf0b57 AS node
FROM docker.io/library/python:3.12.12-slim-bookworm@sha256:593bd06efe90efa80dc4eee3948be7c0fde4134606dd40d8dd8dbcade98e669c

COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/npm
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates \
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
