# Bifrost's static binary includes its dashboard; the stock runtime lacks az.
FROM docker.io/maximhq/bifrost:v2.9.0@sha256:39bd5dd8eb9c827e23521d8814b7b620e68b6a85e5ba6c6f49f59180893870f5 AS bifrost
FROM mcr.microsoft.com/azure-cli:2.93.0@sha256:cf40cc2f8895161698cfb16aec989c60250e66c105b57752b30a20d87d515963 AS datasheets

WORKDIR /opt/bifrost/datasheets
RUN curl -fSL --retry 3 -o pricing.json https://getbifrost.ai/datasheet \
    && curl -fSL --retry 3 -o model-parameters.json https://getbifrost.ai/datasheet/model-parameters

FROM mcr.microsoft.com/azure-cli:2.93.0@sha256:cf40cc2f8895161698cfb16aec989c60250e66c105b57752b30a20d87d515963

USER root
WORKDIR /app
COPY --from=bifrost /app/main /app/main
COPY --from=datasheets /opt/bifrost/datasheets/ /opt/bifrost/datasheets/
RUN mkdir -p /app/data /root/.azure \
    && chmod 711 /root \
    && chmod 1777 /app/data

EXPOSE 8080
