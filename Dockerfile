FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    fortune-mod fortunes-min cowsay netcat-openbsd \
    && rm -rf /var/lib/apt/lists/*

ENV PATH="/usr/games:${PATH}"

WORKDIR /app
COPY wisecow.sh .
RUN sed -i 's/\r$//' wisecow.sh && chmod +x wisecow.sh

EXPOSE 4499
CMD ["./wisecow.sh"]
