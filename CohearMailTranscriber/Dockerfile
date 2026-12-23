FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build
WORKDIR /src
COPY src/CohearMailTranscriber/CohearMailTranscriber.csproj ./
RUN dotnet restore
COPY src/CohearMailTranscriber/. ./
RUN dotnet publish -c Release -o /out --no-restore

FROM mcr.microsoft.com/dotnet/runtime:8.0
RUN apt-get update \
    && apt-get install -y --no-install-recommends ffmpeg \
    && rm -rf /var/lib/apt/lists/*
RUN if ! id -u app >/dev/null 2>&1; then useradd --system --uid 10001 --create-home app; fi
WORKDIR /app
COPY --from=build /out/ ./
USER app
ENTRYPOINT ["dotnet", "CohearMailTranscriber.dll"]
