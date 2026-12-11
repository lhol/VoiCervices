FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build
WORKDIR /src
COPY src/CohearMailTranscriberLinux/CohearMailTranscriberLinux.csproj ./
RUN dotnet restore
COPY src/CohearMailTranscriberLinux/Program.cs ./
RUN dotnet publish -c Release -o /out --no-restore

FROM mcr.microsoft.com/dotnet/runtime:8.0
RUN useradd --system --uid 10001 --create-home app
WORKDIR /app
COPY --from=build /out/ ./
USER app
ENTRYPOINT ["dotnet", "CohearMailTranscriberLinux.dll"]
