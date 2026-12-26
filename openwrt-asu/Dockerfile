ARG BUILD_FROM=docker.io/openwrt/asu:latest
FROM ${BUILD_FROM}

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       jq redis-server podman fuse-overlayfs slirp4netns uidmap aardvark-dns \
    && rm -rf /var/lib/apt/lists/*

COPY run.sh /run.sh
RUN chmod a+x /run.sh

CMD ["/run.sh"]
