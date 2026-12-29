# syntax=docker/dockerfile:1

FROM mcr.microsoft.com/dotnet/aspnet:10.0-alpine AS base
LABEL org.opencontainers.image.title="SIAES API" \
      org.opencontainers.image.description="Sistema Integrado de Atendimento e Execução de Serviços (Tech Challenge - Fase 2)" \
      org.opencontainers.image.source="https://github.com/18SOAT-tech-challenge/siaes-api"

# Suporte completo a globalização (pt-BR / CultureInfo) e fuso horário no Alpine
RUN apk add --no-cache icu-libs icu-data-full tzdata

ENV DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=false \
    ASPNETCORE_HTTP_PORTS=8080 \
    TZ=America/Sao_Paulo

USER $APP_UID
WORKDIR /app
EXPOSE 8080

# --platform=$BUILDPLATFORM acelera builds multiplataforma (amd64/arm64) sem emulação QEMU
FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:10.0 AS build
ARG BUILD_CONFIGURATION=Release
WORKDIR /src

# Copia apenas os .csproj para maximizar o cache de restore das camadas
COPY ["src/SIAES.API/SIAES.API.csproj", "src/SIAES.API/"]
COPY ["src/Application/Application.csproj", "src/Application/"]
COPY ["src/Domain/Domain.csproj", "src/Domain/"]
COPY ["src/Infrastructure/Infrastructure.csproj", "src/Infrastructure/"]
RUN dotnet restore "src/SIAES.API/SIAES.API.csproj"

# Copia somente o código-fonte necessário (alterações em docs/tests/infra não invalidam o cache)
COPY src/ src/
RUN dotnet publish "src/SIAES.API/SIAES.API.csproj" \
    -c "$BUILD_CONFIGURATION" \
    -o /app/publish \
    /p:UseAppHost=false \
    --no-restore

FROM base AS final
WORKDIR /app
COPY --from=build /app/publish .

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD wget -qO- http://127.0.0.1:8080/health/live >/dev/null 2>&1 || wget -qO- http://127.0.0.1:8080/swagger/v1/swagger.json >/dev/null 2>&1 || exit 1

ENTRYPOINT ["dotnet", "SIAES.API.dll"]
