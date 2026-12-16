# syntax=docker/dockerfile:1
FROM ubuntu:26.04 AS test

ARG DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8

RUN --mount=type=bind,source=apt-cache.conf,target=/etc/apt/apt.conf.d/docker-clean \
    --mount=type=cache,id=workbench-26.04-apt,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,id=workbench-26.04-lists,target=/var/lib/apt/lists,sharing=locked \
    apt-get update \
    && apt-get install --yes --no-install-recommends \
        ca-certificates \
        fontconfig \
        python3-gi \
        systemd
