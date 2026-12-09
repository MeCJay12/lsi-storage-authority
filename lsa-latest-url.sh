#!/bin/bash
# Prints the download URL of the newest "LSA for Linux" package on Broadcom's site.
# Usable standalone to check for upstream updates. Requires: curl jq
# shortcut: relies on Broadcom's undocumented website API; if it changes, pin VERSION in the dockerfile.
set -euo pipefail

API="https://www.broadcom.com/api"
SEARCH="support%2Fdownload-search%3Fpg%3D%26pf%3DStorage%2BAdapters%2C%2BControllers%2C%2Band%2BICs%26pn%3D%26pa%3D%26po%3D%26dk%3DLatest%2BLSA%2Bfor%2BLinux%26pl%3D%26l%3Dfalse"

fail() { echo "lsa-latest-url: $*" >&2; exit 1; }

content_id=$(curl -sfL "$API/getmetadata?url=$SEARCH&locale=en-us" | jq -er '.content_id') \
	|| fail "could not query Broadcom download search"

payload=$(jq -nc --arg id "$content_id" '{
	id: $id, type: "Page", locale: "en-us",
	pg: "Storage Adapters, Controllers, and ICs", pf: "Storage Adapters, Controllers, and ICs",
	pn: [], po: "", pa: ["Management Software and Tools"], q: "LSA", pl: "",
	doc_type: "", l: false, "search-for": "pd"
}')

# Highest version wins; on a tie prefer the "Latest LSA for Linux" entry. Versions may carry a "#.#-" prefix.
publication=$(curl -sfL -X POST -H "Content-Type: application/json" -d "$payload" "$API/dnd/getdocuments" | jq -er '
	[ .documents[][]
	  | select((.document_os // []) | index("Linux"))
	  | select(.title | test("^(Latest )?LSA for Linux$")) ]
	| sort_by((.document_asset_version | split("-") | last | split(".") | map(tonumber? // 0)), (.title | startswith("Latest")))
	| last | .publication_number') \
	|| fail "no 'LSA for Linux' download found"

curl -sfL "https://docs.broadcom.com/api/document/download/$publication" | jq -er '.url' | sed 's/ /%20/g' \
	|| fail "could not resolve download URL for publication $publication"
