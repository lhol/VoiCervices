FROM python:3.12-bookworm AS build
ARG FAST_COHERE_REF=main
RUN apt-get update && apt-get install -y --no-install-recommends git build-essential gcc g++ ffmpeg util-linux ca-certificates curl && rm -rf /var/lib/apt/lists/*
WORKDIR /opt
RUN git clone --depth 1 --branch "${FAST_COHERE_REF}" https://github.com/nocdn/fast-cohere-transcribe.git fast
WORKDIR /opt/fast
RUN python -m venv venv \
 && venv/bin/pip install --no-cache-dir 'torch==2.15.0+cpu' --index-url https://download.pytorch.org/whl/cpu \
 && venv/bin/pip install --no-cache-dir 'https://github.com/huggingface/transformers/archive/99072df78023800debf516bf7f37b92ba39ebfeb.tar.gz' 'safetensors==0.8.0' numpy fastapi uvicorn python-multipart
COPY api.py /opt/fast/api.py
COPY entrypoint.sh /opt/fast/entrypoint.sh
RUN chmod +x /opt/fast/entrypoint.sh
EXPOSE 8080
ENTRYPOINT ["/opt/fast/entrypoint.sh"]
