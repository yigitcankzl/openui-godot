# openui-godot Ask-box proxy. No secrets in the image: pass the key at run time with --env-file.
#   docker build -t openui-ask tools/live-proxy
#   docker run -d --name openui-ask --restart unless-stopped --network host --env-file /etc/openui-ask.env openui-ask
FROM node:22-alpine
WORKDIR /app
COPY server.mjs ./
COPY prompts/ ./prompts/
ENV NODE_ENV=production OPENUI_ASK_HOST=127.0.0.1 OPENUI_ASK_PORT=8787
USER node
EXPOSE 8787
HEALTHCHECK --interval=60s --timeout=5s CMD node -e "fetch('http://127.0.0.1:'+(process.env.OPENUI_ASK_PORT||8787)+'/api/health').then(r=>process.exit(r.ok?0:1),()=>process.exit(1))"
CMD ["node", "server.mjs"]
