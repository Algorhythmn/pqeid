FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

# --- Base tooling -----------------------------------------------------------
RUN apt-get update && apt-get install -y --no-install-recommends \
        curl \
        wget \
        unzip \
        git \
        file \
        build-essential \
        pkg-config \
        libssl-dev \
        ca-certificates \
        python3 \
    && rm -rf /var/lib/apt/lists/*

# --- Rust --------------------------------------------------------------------
ENV RUSTUP_HOME=/opt/rustup \
    CARGO_HOME=/opt/cargo \
    PATH=/opt/cargo/bin:$PATH

RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | \
    sh -s -- -y --default-toolchain stable --profile minimal

# --- Android targets + cargo-ndk ---------------------------------------------
RUN rustup target add \
        arm-linux-androideabi \
        aarch64-linux-android \
        armv7-linux-androideabi \
        i686-linux-android \
        x86_64-linux-android \
        x86_64-unknown-linux-gnu \
    && cargo install cargo-ndk

# --- Android NDK ---------------------------------------------------------
# Pin a specific NDK version for reproducibility (matches what the
# 'ubuntu-latest' GitHub runner ships as ANDROID_NDK_LATEST_HOME around
# late 2025/2026 — bump NDK_VERSION if you need a newer one).
ARG NDK_VERSION=r27c
ENV ANDROID_NDK_LATEST_HOME=/opt/android-ndk
ENV ANDROID_NDK_HOME=/opt/android-ndk

RUN wget -q "https://dl.google.com/android/repository/android-ndk-${NDK_VERSION}-linux.zip" -O /tmp/ndk.zip \
    && unzip -q /tmp/ndk.zip -d /opt \
    && mv /opt/android-ndk-${NDK_VERSION} ${ANDROID_NDK_HOME} \
    && rm /tmp/ndk.zip

WORKDIR /workspace

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
