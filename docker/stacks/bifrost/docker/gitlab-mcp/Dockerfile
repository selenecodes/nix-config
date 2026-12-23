FROM node:24.24.0-bookworm-slim@sha256:57701ab7c5e907b8a28c043c4ae5dad66156fc2016bc05602f07d688cf2c0202 AS node
FROM python:3.12.12-slim-bookworm@sha256:593bd06efe90efa80dc4eee3948be7c0fde4134606dd40d8dd8dbcade98e669c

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
