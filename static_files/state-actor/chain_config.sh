#!/bin/bash
# Encodes the network's chain config for the clients that boot from the chain
# config stored in their database.
#
# state-actor stores its own chain config, which only has the forks active at
# genesis. geth and erigon boot from the stored config, so their launchers
# write the package's config (fork schedule, blob schedule, deposit contract)
# over it before starting. Both key it by the genesis hash.
#
# Usage: chain_config.sh <network-configs dir> <output dir>
# Writes to the output dir:
#   geth-key, geth-value  arguments for `geth db put` (rawdb.configKey)
#   erigon-config.dump    mdbx_load input for erigon's Config table
set -euo pipefail

network_configs=$1
out=$2
mkdir -p "$out"

to_hex() {
  od -An -tx1 | tr -d ' \n'
}

# Gloas states keep the EL block hash in latest_block_hash
genesis_hash=$(jq -r '.latest_block_hash // .latest_execution_payload_header.block_hash' "$network_configs/parsed/parsedConsensusGenesis.json")
config_hex=$(jq -cj '.config' "$network_configs/genesis.json" | to_hex)

printf '0x%s%s' "$(printf 'ethereum-config-' | to_hex)" "${genesis_hash#0x}" >"$out/geth-key"
printf '0x%s' "$config_hex" >"$out/geth-value"

printf 'VERSION=3\nformat=bytevalue\ndatabase=Config\ntype=btree\nHEADER=END\n %s\n %s\nDATA=END\n' \
  "${genesis_hash#0x}" "$config_hex" >"$out/erigon-config.dump"

echo "chain config keyed by genesis $genesis_hash"
