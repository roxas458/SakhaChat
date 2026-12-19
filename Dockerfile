FROM node:22-bookworm-slim
WORKDIR /app
COPY package*.json ./
RUN npm install --omit=dev
COPY . .
RUN mkdir -p /data && chown -R node:node /data /app
USER node
ENV DATABASE_PATH=/data/sakhachat.db
EXPOSE 3000
CMD ["npm","start"]
