# Stage 1: The "Forge" (Builder)
# This is where the environment is messy. We have:
# The Compiler/Tools: Node, Yarn, Python (sometimes needed for building packages).
# Dev Dependencies: jest, eslint, prettier.
# Source Code: Raw .js files, test files (.test.js), and config files.
# Running yarn install, running yarn lint, and running yarn run coverage.

# Stage 2: The "Vault" (Runner)
# This is final production image. We start with a clean, empty slate (usually a fresh node:alpine base). 
# Then, we selectively reach back into Stage 1 and grab only three things:
# node_modules: But only the ones required to run (though in many Node setups, we just copy the whole folder built in stage 1 
# to ensure compatibility).
# src (or dist): The actual application logic.
# Config files: Things like ecosystem.config.json for PM2.


# STAGE 1: Build & Test
FROM node:20-alpine AS builder

# Set up the working directory
WORKDIR /usr/src/node-app

# Copy dependency files first for better layer caching
COPY package.json yarn.lock ./

# Install ALL dependencies (including those needed for tests/coverage),runs "BUILD" step,creates /usr/src/node-app/node_modules folder
RUN yarn install --pure-lockfile

# Copy the rest of the source code
# our package.json has the test scripts.
# tests/ folder has the test logic
# src/ folder has the code being tested. Docker needs all of them in the builder stage to execute npm run coverage. 
# If only copied the production files, the tests would fail because they couldn't find the test files!
COPY . .


# This command cleans up application before it goes into production.
# While a standard yarn install brings in every tool used for development, this version strips the project down to its bare essentials.
# --production This is the most critical flag. In package.json, we have dependencies (things needed to run the app, like express) and devDependencies
# (things needed to build/test the app, like jest, eslint, and sonar-scanner).
# Without this flag: Yarn installs both lists.
# With this flag: Yarn deletes (or skips) everything in the devDependencies list.
# --ignore-scripts:Many Node packages have "hooks" that run automatically (like postinstall or preinstall).
# The Benefit: It prevents packages from running arbitrary code during the install process.
# --prefer-offline
# This tells Yarn to check the local cache first. If the package is already there (from previous yarn install in Stage 1),
# it uses that instead of reaching out to the internet or your Nexus server again.

RUN yarn install --production --ignore-scripts --prefer-offline

# STAGE 2: Production Runner
# In Stage 2, we selectively "harvest" only the essential folders needed to run the app. 
# We are copying exactly two main folders and one file:
# 1. The node_modules folder
# From: /usr/src/node-app/node_modules
# To: ./node_modules
# Why: This contains all  external libraries (Express, Joi, Mongoose, etc.).
# DevOps Note: In Stage 1, we installed everything. We followed the "pruning" step (yarn install --production), this folder is now light and free of testing tools.
# 2. The src folder
# From: /usr/src/node-app/src
# To: ./src
# Why: This is actual application logic. By copying it into a folder named src, we ensure that code’s internal references and package.json
# entry point ("main": "src/index.js") remain valid.
# 3. The package.json file
# From: /usr/src/node-app/package.json
# To: ./package.json
# Why: Even though we don't need it to "install" things anymore, Node.js often looks at this file to determine the version, the entry point, and other metadata while the app is running.

FROM node:20-alpine AS runner

# Set production environment
ENV NODE_ENV=production

# /usr/src/node-app: This is a classic "Linux-style" path. In the Linux world, /usr/src is a traditional place for source code

WORKDIR /usr/src/node-app

# Install dependencies needed for HTTPS and download

RUN apk add --no-cache wget ca-certificates

# Create the directory and Download the AWS Global Bundle certificate
# We combine these steps to reduce layer size and ensure the folder exists
RUN mkdir -p /app/certs && \
    wget https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem -O /app/certs/global-bundle.pem

# 3. Give the 'node' user permission
# We fix permissions for both the app directory and the certs directory
RUN chown -R node:node /usr/src/node-app && \
    chown -R node:node /app

# Copy production-ready node_modules from builder
# To define the app metadata.
COPY --from=builder --chown=node:node /usr/src/node-app/package.json ./
# To provide the required libraries
COPY --from=builder --chown=node:node /usr/src/node-app/node_modules ./node_modules

# Copy application source code
# Take the code from the builder's src folder and put it into /usr/src/node-app/src in the new image
# In package.json,we have: "main": "src/index.js". If we copy everything into the root, Node will look for a src folder, not find it,
# and the container will crash immediately because it can't find the entry point.
# ./src: /usr/src/node-app/src/index.js
COPY --from=builder --chown=node:node /usr/src/node-app/src ./src

# Switch to non-root user for security
USER node

EXPOSE 3000

CMD ["node", "src/index.js"]