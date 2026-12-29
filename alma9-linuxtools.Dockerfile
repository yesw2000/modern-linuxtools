FROM centos:centos7 AS centos7
# FROM registry.cern.ch/docker.io/cern/alma9-base AS cern_alma9
FROM docker.io/cern/alma9-base AS cern_alma9
# FROM mambaorg/micromamba:latest as micromamba

FROM almalinux:9

# bzip2, tar, etc. are general utilities needed at build/runtime
#
RUN yum -y install which file git bzip2 wget \
    && dnf -y update \
    && yum -y clean all \
    && cd /tmp && rm -f tmp* yum.log

# Automatic defined variable(s)
ARG TARGETARCH

# path prefix for micromamba to install pkgs into
#
ARG prefix=/opt/conda
ARG Micromamba_ver=2.4.0
ARG Mamba_exefile=bin/micromamba
ENV MAMBA_EXE=/$Mamba_exefile MAMBA_ROOT_PREFIX=$prefix CONDA_PREFIX=$prefix
ENV TEALDEER_CACHE_DIR=$prefix/.cache/tealdeer

ENV PATH=${prefix}/bin:${PATH}

# Updates all installed packages on the system
# RUN dnf update -y

# Install micromamba
#
# Downloaded from the official GitHub releases (raw binary) because
# micromamba.snakepit.net serves an expired TLS certificate.
# Release tags use a build suffix, e.g. 2.4.0 -> tag "2.4.0-0".
COPY _activate_current_env.sh /usr/local/bin/
RUN mamba_arch="linux-64" && if [ "$TARGETARCH" = "arm64" ]; then \
       mamba_arch="linux-aarch64"; \
    fi \
    && curl -Lf --retry 3 -o /$Mamba_exefile \
       https://github.com/mamba-org/micromamba-releases/releases/download/${Micromamba_ver}-0/micromamba-$mamba_arch \
    && chmod a+rx /$Mamba_exefile \
    && mkdir -p $prefix/bin && chmod a+rx $prefix \
    && ln $MAMBA_EXE $prefix/bin/ \
    && micromamba config append --system channels conda-forge \
    && echo "source /usr/local/bin/_activate_current_env.sh" >> ~/.bashrc

# install rust, tealdeer, and uv
#
RUN micromamba install -y rust tealdeer uv \
    && $prefix/bin/tldr --update \
    && micromamba clean -y -a -f

# install search and explorer tools:
#   ripgrep, ugrep, skim, fzf
RUN micromamba install -y ripgrep ugrep skim fzf \
    && micromamba clean -y -a -f

# install image tools:
#   crane, dive
RUN micromamba install -y crane dive \
    && micromamba clean -y -a -f 

# install process and history tools:
#   procs, btop, zenith, bottom, mcfly
RUN micromamba install -y procs btop mcfly \
    && micromamba clean -y -a -f 

# file/storage tools:
#   fd-find, broot, yazi, lsd-rust, eza, bat, glow
#   duf, dust
#   rip2
RUN micromamba install -y fd-find broot yazi lsd-rust eza \
    bat glow-md duf dust rip2 \
    && micromamba clean -y -a -f 

# git tools:
#   GitHub CLI (gh), git-delta, git-lfs, lazygit
RUN micromamba install -y gh git-delta git-lfs lazygit \
    && micromamba clean -y -a -f 

# Other tools:
#  hyperfine, direnv, zellij, asciinema
# Remove the tool "tput" which may conflict with the system ncurses
RUN micromamba install -y hyperfine direnv zellij asciinema \
    && rm -f $prefix/bin/tput \
    && micromamba clean -y -a -f 

# tools through cargo: mcat treemd
# the compiler gcc is required to install cargo packages
RUN micromamba install -y -c conda-forge gcc \
    && cargo install mcat treemd --root $prefix \
    && micromamba uninstall -y gcc \
    && rm -rf $HOME/.cargo \
    && micromamba clean -y -a -f

# install shflow-tui: TUI to trace how Bash, Zsh, and Python commands run
#   https://github.com/BNLNPPS/shflow-tui
# Build-env.sh --slim creates .venv (no pip; packages installed with uv) and
# .lsp (bash-language-server); it installs Python 3.11 with dnf and Node.js
# under .node/ if they are missing. setupMe.sh sources /opt/shflow/shflow.sh.
# Remove the files not needed at runtime (.git, tests, build scripts, caches).
RUN git clone https://github.com/BNLNPPS/shflow-tui.git /opt/shflow \
    && cd /opt/shflow \
    && ./Build-env.sh --slim -P -V 3.11 \
    && rm -rf .git verification Screenshot-shflow_tui.png \
              test_tui.py verify.sh requirements.txt Build-env.sh .uv \
    && rm -rf $HOME/.npm $HOME/.cache \
    && dnf -y clean all

# Add this line to invalidate the cache from this point
# For example: docker build --build-arg CACHE_BUSTER=$(date +%s)
ARG CACHE_BUSTER=some-random-string
RUN echo "The following commands will be re-run"

# copy libssl.so.10 to make jupter-labhub from centos7-based host work
# COPY --from=centos7  /lib64/libfreebl3.so /lib64/libcrypt.so.1 /lib64/libcrypto.so.10 \
#      /lib64/libssl.so.10 /lib64/libtinfo.so.5 /lib64/libncursesw.so.5 /lib64/libffi.so.6 /lib64


# set PATH and LD_LIBRARY_PATH for the container
#
ENV LD_LIBRARY_PATH=/usr/lib64:$prefix/lib \
    LC_ALL=C.UTF-8 \
    LANG=C.UTF-8

# copy setup script and readme file
#
COPY setupMe.sh list-of-tools.md /
# COPY setupMe.sh printme.sh /
# RUN cp /printme.sh /etc/profile.d/

# Singularity
# RUN mkdir -p /.singularity.d/env \
#    && cp /printme.sh /.singularity.d/env/99-printme.sh

COPY entrypoint.sh /
RUN chmod 755 /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]
CMD ["/bin/bash"]
