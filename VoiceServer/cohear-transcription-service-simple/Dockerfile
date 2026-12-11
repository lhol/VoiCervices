FROM python:3.12-slim
RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg ca-certificates curl tini && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app ./app
RUN useradd -r -u 10001 service && mkdir -p /data /tmp/cohear && chown -R service:service /data /tmp/cohear
USER service
ENV PYTHONUNBUFFERED=1
EXPOSE 8080 10300
ENTRYPOINT ["/usr/bin/tini","--"]
CMD ["python","-m","app.main"]
