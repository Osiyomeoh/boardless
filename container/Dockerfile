# x86_64 Linux host for the QNX SDP 8.0 tools. On an Apple Silicon Mac, Docker Desktop runs it under Rosetta.
# Ubuntu 24.04 is a supported SDP 8.0 host from 8.0.2 onward (QNX SDP 8.0.2 release notes).
# No QNX software is in this image: the SDP is installed by `boardless setup` into the boardless-home volume,
# under the user's own myQNX licence.
FROM --platform=linux/amd64 ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl unzip xz-utils file sudo less vim-tiny procps iproute2 \
      net-tools iputils-ping openssh-client python3 make \
      qemu-system-x86 qemu-utils \
      libgtk-3-0 libxtst6 libnss3 libasound2t64 \
 && rm -rf /var/lib/apt/lists/*
RUN userdel -r ubuntu 2>/dev/null; useradd -m -u 1000 -s /bin/bash qnx && echo 'qnx ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/qnx
USER qnx
WORKDIR /home/qnx
CMD ["bash", "-l"]
