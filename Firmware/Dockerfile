# Toolchain and QMK tree for building Firmware/keymap.
#
# Mirrors Oryx's own build: ZSA's QMK fork compiled with Debian bookworm's
# arm-none-eabi-gcc 12.2.1, so an unmodified Oryx export reproduces Oryx's binary.
FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
        binutils-arm-none-eabi \
        ca-certificates \
        dfu-util \
        gcc-arm-none-eabi \
        git \
        libnewlib-arm-none-eabi \
        make \
        python3 \
        python3-pip \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install --no-cache-dir --break-system-packages qmk==1.2.0

# zsa/qmk_firmware, branch firmware25 (the "firmware v25.0" badge in Oryx).
ARG QMK_COMMIT=93b2b9ec3368f86c5eb5a2e3f934049f8daef885
ENV QMK_HOME=/qmk_firmware
WORKDIR /qmk_firmware
RUN git init --quiet . \
    && git remote add origin https://github.com/zsa/qmk_firmware.git \
    && git fetch --quiet --depth 1 origin "$QMK_COMMIT" \
    && git checkout --quiet FETCH_HEAD \
    && git submodule --quiet update --init --depth 1 \
        lib/chibios lib/chibios-contrib lib/lufa lib/printf modules/zsa
