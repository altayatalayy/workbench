#!/bin/bash

case ${!#} in
    docker.io | runc) echo installed ;;
    *) exit 1 ;;
esac
