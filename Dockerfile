# Il manifest della release è firmato dal progetto con Minisign.
# La base di esecuzione è quella NVIDIA già usata per Tandem.
FROM nvidia/cuda:13.2.1-runtime-ubuntu24.04@sha256:4c17c2e7474ca1d470428b25e87e95756f51e7da3b663859894a03bc5a7ebdae
LABEL org.opencontainers.image.source="https://github.com/jesdga95/basalt" \
      org.opencontainers.image.revision="a4cfc94f798402d9895a55a68fdd3fafcc6ec429" \
      org.opencontainers.image.version="0.10.0"

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl python3 minisign && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/basalt
ADD --checksum=sha256:2b8a6307b9d505718e0b5d401d92d9b70178c515183cdfdc860af590517a1618 https://github.com/jesdga95/basalt/releases/download/v0.10.0/release.json /tmp/
ADD --checksum=sha256:787ea1a202a1f33c171071d4466c2f046c4840916eee782a116bb534e204a034 https://github.com/jesdga95/basalt/releases/download/v0.10.0/release.json.minisig /tmp/
ADD --checksum=sha256:9770620da927d1cb6e6d3e0a5235f04f3cd12d49457ae837060ded0833251392 https://github.com/jesdga95/basalt/releases/download/v0.10.0/basalt-v0.10.0-linux-x64.tar.gz /tmp/
RUN minisign -Vm /tmp/release.json -P RWRhA2IaIZdjqpYwsI09d0kn79OedZqql6BE0BIpxuM49IRvLdET+a65 \
    && grep -Fq 'a4cfc94f798402d9895a55a68fdd3fafcc6ec429' /tmp/release.json \
    && grep -Fq '9770620da927d1cb6e6d3e0a5235f04f3cd12d49457ae837060ded0833251392' /tmp/release.json \
    && tar -xzf /tmp/basalt-v0.10.0-linux-x64.tar.gz --strip-components=1 --no-same-owner

# Stessa versione e SHA-256 di cmake/python_env.cmake.
ADD --checksum=sha256:23bf5552d220e0842b65c862097b2ebaeba0064b74eda5e565e77fd25969d8c8 https://github.com/astral-sh/uv/releases/download/0.12.19/uv-x86_64-unknown-linux-gnu.tar.gz /tmp/
RUN tar -xzf /tmp/uv-x86_64-unknown-linux-gnu.tar.gz -C /tmp --no-same-owner \
    && /tmp/uv-x86_64-unknown-linux-gnu/uv sync --locked --no-dev --no-build \
         --no-cache --no-python-downloads --python /usr/bin/python3

ENV HOME=/data PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
USER 1000:1000
ENTRYPOINT ["/opt/basalt/bin/basalt","serve"]
