FROM python:3.13-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt && useradd --uid 10001 --create-home ronic && mkdir /data && chown ronic /data
COPY ronic_server.py .
USER ronic
EXPOSE 8000
CMD ["uvicorn", "ronic_server:app_from_env", "--factory", "--host", "0.0.0.0", "--port", "8000", "--no-access-log", "--no-proxy-headers"]
