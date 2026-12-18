# syntax=docker/dockerfile:1
ARG RELEASE=26.04
FROM ubuntu:${RELEASE} AS test

ARG RELEASE
ARG DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8

RUN --mount=type=bind,source=apt-cache.conf,target=/etc/apt/apt.conf.d/docker-clean \
    --mount=type=cache,id=workbench-${RELEASE}-apt,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,id=workbench-${RELEASE}-lists,target=/var/lib/apt/lists,sharing=locked \
    apt-get update \
    && apt-get install --yes --no-install-recommends \
        ca-certificates \
        fontconfig \
        python3-gi \
        systemd
