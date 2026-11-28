# Bifrost's static binary includes its dashboard; the stock runtime lacks az.
FROM maximhq/bifrost:v2.5.0 AS bifrost
FROM mcr.microsoft.com/azure-cli:2.93.0 AS datasheets

WORKDIR /opt/bifrost/datasheets
RUN curl -fSL --retry 3 -o pricing.json https://getbifrost.ai/datasheet \
    && curl -fSL --retry 3 -o model-parameters.json https://getbifrost.ai/datasheet/model-parameters

FROM mcr.microsoft.com/azure-cli:2.93.0

USER root
WORKDIR /app
COPY --from=bifrost /app/main /app/main
COPY --from=datasheets /opt/bifrost/datasheets/ /opt/bifrost/datasheets/
RUN mkdir -p /app/data /root/.azure \
    && chmod 711 /root \
    && chmod 1777 /app/data

EXPOSE 8080
