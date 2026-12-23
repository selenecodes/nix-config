# Bifrost's static binary includes its dashboard; the stock runtime lacks az.
FROM maximhq/bifrost:v2.9.2@sha256:1d0a243bf1d1c3e52c4673e0b8a0fca937774c3172e46023d1b5865cde76352e AS bifrost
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
