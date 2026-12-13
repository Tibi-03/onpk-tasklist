FROM node:22
WORKDIR /usr/local/app

COPY package.json ./
RUN npm install --omit=dev

COPY server.js ./

EXPOSE 8080

USER node

CMD ["node", "server.js"]
