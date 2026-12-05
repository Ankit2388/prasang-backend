# =============================================================================
# Stage 1: Base — shared Node.js image with common settings
# =============================================================================
FROM node:20-alpine AS base

# Install dumb-init for proper signal handling (PID 1 problem)
RUN apk add --no-cache dumb-init

WORKDIR /app

# =============================================================================
# Stage 2: Dependencies — install ALL deps (incl. devDependencies for build)
# =============================================================================
FROM base AS deps

COPY package.json package-lock.json ./

# Install all dependencies (dev included) for the build step
RUN npm ci --frozen-lockfile

# =============================================================================
# Stage 3: Builder — compile TypeScript to JavaScript
# =============================================================================
FROM deps AS builder

COPY tsconfig.json ./
COPY src ./src

# Build: rimraf dist && tsc && tsc-alias
RUN npm run build

# =============================================================================
# Stage 4: Production — lean image with only production deps + compiled dist
# =============================================================================
FROM base AS production

ENV NODE_ENV=production

# Create a non-root user for security
RUN addgroup -S appgroup && adduser -S appuser -G appgroup

COPY package.json package-lock.json ./

# Install production-only dependencies
RUN npm ci --frozen-lockfile --omit=dev && npm cache clean --force

# Copy compiled output from builder stage
COPY --from=builder /app/dist ./dist

# Create log directory and assign ownership
RUN mkdir -p /app/logs && chown -R appuser:appgroup /app

# Switch to non-root user
USER appuser

EXPOSE 5001

# Use dumb-init as PID 1 to forward signals properly to the Node process
ENTRYPOINT ["dumb-init", "--"]
CMD ["node", "dist/server.js"]

# =============================================================================
# Stage 5: Development — hot-reload with tsx watch
# =============================================================================
FROM deps AS development

ENV NODE_ENV=development

COPY tsconfig.json ./
COPY src ./src

EXPOSE 5001

ENTRYPOINT ["dumb-init", "--"]
CMD ["npx", "tsx", "watch", "src/server.ts"]
