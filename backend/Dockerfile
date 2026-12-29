FROM node:22-slim

WORKDIR /app

COPY package.json ./
COPY src ./src

ENV NODE_ENV=production
ENV HOST=0.0.0.0
ENV PORT=4000
ENV DB_PATH=/app/data/masar.db

RUN mkdir -p /app/data

EXPOSE 4000

CMD ["node", "src/server.js"]
