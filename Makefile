-include .env
export

.PHONY: up up-sandbox down bootstrap download-data ps logs shell

up:
	docker compose up -d --build
	$(MAKE) bootstrap

up-sandbox:
	S3_BUCKET=$(S3_SANDBOX_BUCKET) \
	WAREHOUSE_NAME=nyc_mobility_sandbox \
	WAREHOUSE_PATH=s3://$(S3_SANDBOX_BUCKET)/warehouse \
	$(MAKE) up

down:
	docker compose down

bootstrap:
	docker compose exec -T spark-master bash /app/scripts/bootstrap-catalog.sh

download-data:
	./scripts/download-data.sh $(MONTH)

ps:
	docker compose ps

logs:
	docker compose logs -f --tail=100

shell:
	docker compose exec spark-master bash
