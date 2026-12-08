ARG NODE_IMAGE=node:24.19.0-bookworm-slim
FROM ${NODE_IMAGE}
ENV NODE_ENV=production \
    AICLASS_CLASSROOM_DATA_DIR=/data \
    AICLASS_CLASSROOM_HOST=0.0.0.0 \
    AICLASS_CLASSROOM_PORT=8789
WORKDIR /app
RUN install -d -o node -g node -m 0700 /data
COPY --chown=node:node service.mjs /app/service.mjs
USER node
EXPOSE 8789
HEALTHCHECK --interval=10s --timeout=4s --retries=3 \
    CMD node -e "fetch('http://127.0.0.1:'+process.env.AICLASS_CLASSROOM_PORT+'/healthz',{signal:AbortSignal.timeout(3000)}).then(r=>{if(!r.ok)process.exitCode=1}).catch(()=>{process.exitCode=1})"
CMD ["node", "/app/service.mjs"]
