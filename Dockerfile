# ============================================================
#  PRCL-01 Data Warehousing – ETL Runner Dockerfile
# ============================================================

FROM python:3.11-slim

# System dependencies for psycopg2 and pymysql
RUN apt-get update && apt-get install -y \
    gcc \
    libpq-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Install Python dependencies first (layer caching)
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy ETL scripts
COPY etl_pipeline.py .
COPY create_warehouse.sql .
COPY analytical_queries.sql .

# Run the ETL pipeline
CMD ["python", "etl_pipeline.py"]
