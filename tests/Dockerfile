FROM ubuntu:26.04

ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install --yes --no-install-recommends \
        fontconfig python3-gi systemd && \
    rm --recursive --force /var/lib/apt/lists/*
