FROM debian:bookworm AS build
ARG COHEAR_REF=master
RUN apt-get update && apt-get install -y --no-install-recommends git cmake ninja-build g++ ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /src
RUN git clone --depth 1 --branch "${COHEAR_REF}" https://github.com/5z3f/cohear.git
WORKDIR /src/cohear
RUN cmake --preset release && cmake --build --preset release
FROM python:3.12-slim-bookworm
RUN pip install --no-cache-dir fastapi uvicorn python-multipart
WORKDIR /opt/cohear
COPY --from=build /src/cohear/bin/release/cohear /usr/local/bin/cohear
COPY api.py /opt/cohear/api.py
EXPOSE 8080
CMD ["uvicorn","api:app","--host","0.0.0.0","--port","8080"]
