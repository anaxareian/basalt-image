# Basalt + the GGUF-to-pack converter, as an image Olares can pull.
# Olares pulls images and never builds them, so push this to a registry the node
# can reach (see build.sh). Build needs no GPU: the CUDA toolkit is linked from
# the base image, and the runtime needs the driver + container toolkit at deploy.
#
# THE BUILD NEEDS GENERAL INTERNET: it fetches apt packages, the Basalt release
# archive, the git tag, and pip wheels. Build it on a machine with plain egress
# (a laptop, or the Olares host itself) — not inside a sandboxed container that
# can only reach a registry mirror.
FROM nvidia/cuda:13.4.3-runtime-ubuntu24.04

ARG BASALT_VERSION=v0.7.1
ARG BASALT_REPO=jesdga95/basalt
ENV DEBIAN_FRONTEND=noninteractive PIP_BREAK_SYSTEM_PACKAGES=1

# The prebuilt linux-x64 archive needs the CUDA 13 runtime libraries, glibc >= 2.38,
# and libstdc++ providing GLIBCXX_3.4.32 (Ubuntu 24.04 has both). ffmpeg serves the
# vision inputs; git fetches tools/convert, which builds the .basalt pack.
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl xz-utils git \
      python3 python3-venv python3-pip \
      ffmpeg libgomp1 libstdc++6 \
 && rm -rf /var/lib/apt/lists/*

# The release asset keeps the "v" in its name, and the archive unpacks into a
# versioned directory (basalt-v0.7.1-linux-x64/), so strip one path component.
RUN curl -fL --retry 3 -o /tmp/basalt.tgz \
      "https://github.com/${BASALT_REPO}/releases/download/${BASALT_VERSION}/basalt-${BASALT_VERSION}-linux-x64.tar.gz" \
 && mkdir -p /opt/basalt && tar -xzf /tmp/basalt.tgz -C /opt/basalt --strip-components=1 && rm -f /tmp/basalt.tgz \
 && git clone --depth 1 --branch "${BASALT_VERSION}" "https://github.com/${BASALT_REPO}" /opt/basalt/src

# The converter runs in its own venv; the archive's venv at /opt/basalt/.venv stays untouched.
RUN python3 -m venv /opt/convert/venv \
 && /opt/convert/venv/bin/pip install --no-cache-dir -r /opt/basalt/src/requirements.txt

# The serve runtime uses system python (bin/basalt → serve module), not the converter
# venv, so install the same requirements into system python too (break-system-packages).
RUN pip3 install --break-system-packages --no-cache-dir -r /opt/basalt/src/requirements.txt

# Olares runs workloads as uid 1000: the engine, its venv and the converter write
# nothing under /opt, so read+execute is enough, and /data belongs to uid 1000.
RUN chown -R 1000:1000 /opt/basalt /opt/convert && mkdir -p /data && chown 1000:1000 /data

# This build-time check resolves every shared library the engine loads at start:
# CUDA 13 runtime, glibc, libstdc++. A missing one fails the build, not the install.
RUN /opt/basalt/bin/basalt --help > /dev/null

ENV PATH="/opt/basalt/bin:${PATH}" PYTHONUNBUFFERED=1
WORKDIR /data
EXPOSE 8080
CMD ["/bin/bash"]
