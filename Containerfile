ARG DIST_ID=ubuntu
ARG DIST_VERSION=24.04
FROM ${DIST_ID}:${DIST_VERSION} AS build

ARG DIST_ID=ubuntu
ARG DIST_VERSION=24.04
ARG OBK_REF=eea66aff18ac14cc43fa1273afd68729be5b5e67
ENV DEBIAN_FRONTEND=noninteractive
ENV DIST=${DIST_ID}${DIST_VERSION}

RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        git \
        cmake \
        ninja-build \
        build-essential \
        file \
        pkg-config \
        libibus-1.0-dev \
        libfcitx5core-dev \
        libzstd-dev \
        qtbase5-dev \
        libqt5svg5-dev \
        fakeroot \
        dpkg-dev \
    && rm -rf /var/lib/apt/lists/*

RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
        | sh -s -- -y --profile minimal --default-toolchain stable

RUN git clone --filter=blob:none --no-checkout \
        https://github.com/OpenBangla/OpenBangla-Keyboard.git /src \
    && git -C /src checkout --detach "${OBK_REF}" \
    && git -C /src submodule update --init --recursive

RUN set -eu; \
    . /root/.cargo/env; \
    arch="$(dpkg --print-architecture)"; \
    export ARCH_SUFFIX="_${arch}"; \
    cmake -S /src -B /build -G Ninja \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DENABLE_BOTH=ON \
        -DCPACK_GENERATOR=DEB \
        -DCMAKE_BUILD_TYPE=Release; \
    cmake --build /build; \
    cmake --build /build --target package; \
    mkdir /out; \
    cp /build/*.deb /out/

FROM ${DIST_ID}:${DIST_VERSION} AS runtime
COPY --from=build /out/ /debs/
CMD ["/usr/bin/true"]
