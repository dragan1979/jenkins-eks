#Makefile for Node-Mongo Docker Project

.PHONY: up down restart logs shell test clean

# Start the whole stack in the background
up:
	docker-compose up -d

# Stop and remove containers
down:
	docker-compose down

# Force a rebuild (useful when you change the Dockerfile or .env)
rebuild:
	docker-compose up -d --build

# View real-time logs for the app
logs:
	docker-compose logs -f app

# Jump into the App container shell
shell:
	docker exec -it node-app-container sh

# Jump into the Mongo shell
db-shell:
	docker exec -it mongodb-container mongosh