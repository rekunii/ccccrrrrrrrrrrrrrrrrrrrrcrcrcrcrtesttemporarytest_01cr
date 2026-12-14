FROM rubylang/ruby:4.0.10-resolute AS ruby

FROM crystallang/crystal:1.22.3

RUN apt-get update \
    && apt-get install -y --no-install-recommends libgdbm-dev libncurses-dev libreadline-dev \
    && rm -rf /var/lib/apt/lists/*

COPY --from=ruby /usr/local/ /usr/local/
RUN ldconfig && ruby --version

WORKDIR /workspace
CMD ["bash"]
