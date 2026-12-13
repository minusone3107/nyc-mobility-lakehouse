FROM apache/spark:3.5.10-scala2.12-java11-python3-r-ubuntu

USER root

# Pin Maven coordinates explicitly so jobs start fast and deterministically
# (no runtime Maven downloads; same image runs on K8s in repo 3).
ARG ICEBERG_VERSION=1.12.0
ARG HADOOP_AWS_VERSION=3.3.4
ARG AWS_SDK_V1_VERSION=1.12.262
ARG MAVEN_BASE=https://repo1.maven.org/maven2

RUN curl -fsSL -o /opt/spark/jars/iceberg-spark-runtime-3.5_2.12-${ICEBERG_VERSION}.jar \
      ${MAVEN_BASE}/org/apache/iceberg/iceberg-spark-runtime-3.5_2.12/${ICEBERG_VERSION}/iceberg-spark-runtime-3.5_2.12-${ICEBERG_VERSION}.jar \
 && curl -fsSL -o /opt/spark/jars/iceberg-aws-bundle-${ICEBERG_VERSION}.jar \
      ${MAVEN_BASE}/org/apache/iceberg/iceberg-aws-bundle/${ICEBERG_VERSION}/iceberg-aws-bundle-${ICEBERG_VERSION}.jar \
 && curl -fsSL -o /opt/spark/jars/hadoop-aws-${HADOOP_AWS_VERSION}.jar \
      ${MAVEN_BASE}/org/apache/hadoop/hadoop-aws/${HADOOP_AWS_VERSION}/hadoop-aws-${HADOOP_AWS_VERSION}.jar \
 && curl -fsSL -o /opt/spark/jars/aws-java-sdk-bundle-${AWS_SDK_V1_VERSION}.jar \
      ${MAVEN_BASE}/com/amazonaws/aws-java-sdk-bundle/${AWS_SDK_V1_VERSION}/aws-java-sdk-bundle-${AWS_SDK_V1_VERSION}.jar

WORKDIR /app

COPY jobs/requirements.txt /app/requirements.txt
RUN pip3 install --no-cache-dir -r /app/requirements.txt

COPY jobs /app/jobs

# Local scratch dir for Spark shuffle/spill (mounted from host volume in Compose)
RUN mkdir -p /tmp/spark-local && chown -R spark:spark /app /tmp/spark-local

USER spark

ENV PYTHONPATH=/app
