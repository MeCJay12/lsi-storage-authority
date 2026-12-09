FROM debian:trixie AS builder

# Empty VERSION = fetch the newest "LSA for Linux" from Broadcom.
# Pin a release with --build-arg VERSION=<zip name>, e.g. 008.018.012.000_MR_8.18_AV1_LSA_Linux.zip
ARG VERSION=""
ARG BASEURL="https://docs.broadcom.com/docs-and-downloads"

RUN apt -y update && \
	apt -y install wget unzip curl jq ca-certificates && \
	rm -rf /var/lib/apt/lists/*

COPY lsa-latest-url.sh /

RUN if [ -n "$VERSION" ]; then URL="${BASEURL}/${VERSION}"; else URL=$(bash /lsa-latest-url.sh); fi && \
	echo "Downloading LSA from: $URL" && \
	mkdir /MSM && \
	wget -O /MSM.zip "$URL" && \
	unzip -d /MSM /MSM.zip && \
	cd /MSM && \
	find . -iname '*.zip' -exec sh -c 'unzip -o -d "${0%.*}" "$0"' '{}' ';' && \
	find . -iname '*.zip' -delete && \
	# Zip layout differs between releases; take the installer built for the newest gcc (matches Debian trixie)
	INSTALLER=$(find /MSM -path '*LSA_Linux/gcc_*/install_deb.sh' | sort -V | tail -n 1) && \
	{ [ -n "$INSTALLER" ] || { echo "No LSA_Linux/gcc_*/install_deb.sh found in $URL" >&2; exit 1; }; } && \
	echo "Using installer: $INSTALLER" && \
	mv "$(dirname "$INSTALLER")" /LSA

# Final stage
FROM debian:trixie

ENV WEB_PORT=2463
ENV LSA_PORT=9000

ENV PASSWORD="password"
ENV TERM=xterm
ENV DEBIAN_FRONTEND=noninteractive

RUN apt -y update && \
  apt -y install libldap2 procps wget

COPY entrypoint.sh /
COPY LsiSASH /
RUN chmod +x /entrypoint.sh

COPY --from=builder /LSA /MSM/LSA

WORKDIR /MSM/LSA

RUN apt -y install ./LSA_lib_utils2-*_amd64.deb && \
	chmod +x ./RunDEB.sh && \
	bash install_deb.sh -s $WEB_PORT $LSA_PORT 2 && \
	cp /LsiSASH /etc/init.d/LsiSASH && \
	mkdir -p /usr/local/var/log/ && \
	touch /usr/local/var/log/slpd.log && \
	mv /opt/lsi/LSIStorageAuthority /opt/lsi/backup && \
	cd / && \
	rm -rf /MSM && \
	apt -y autoremove && \
  apt -y clean && \
	rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

WORKDIR /
HEALTHCHECK --start-period=60s CMD wget --spider -q http://localhost:$WEB_PORT 1>/dev/null || exit 1
ENTRYPOINT ["/entrypoint.sh"]