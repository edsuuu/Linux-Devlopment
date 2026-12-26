ARG BASE=ubuntu:24.04
FROM ${BASE}

# A imagem oficial traz um policy-rc.d que impede serviço de subir na instalação.
# Máquina de verdade não tem isso, então ele sai.
RUN apt-get update \
    && apt-get install -y --no-install-recommends systemd systemd-sysv dbus sudo curl ca-certificates python3 \
    && rm -f /usr/sbin/policy-rc.d \
    && useradd --create-home --shell /bin/bash dev \
    && echo 'dev ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/dev

# Dados do Docker de dentro em volume: overlay em cima de overlay não monta.
VOLUME ["/var/lib/docker", "/var/lib/containerd"]

STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
