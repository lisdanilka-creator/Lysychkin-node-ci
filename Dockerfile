FROM node:24-alpine AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts
COPY build.js ./
COPY public ./public
RUN npm run build

FROM node:24-alpine AS runtime
ARG APP_REVISION=local
ENV NODE_ENV=production PORT=3000 APP_REVISION=${APP_REVISION}
WORKDIR /app
COPY --chown=node:node index.js package.json ./
COPY --from=build --chown=node:node /app/dist ./dist
USER node
EXPOSE 3000
HEALTHCHECK --interval=5s --timeout=3s --start-period=10s --retries=3 \
  CMD node -e "fetch('http://127.0.0.1:3000/health').then(r=>{if(!r.ok)process.exit(1)}).catch(()=>process.exit(1))"
CMD ["node", "index.js"]
