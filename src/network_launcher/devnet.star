shared_utils = import_module("../shared_utils/shared_utils.star")
el_cl_genesis_data = import_module(
    "../prelaunch_data_generator/el_cl_genesis/el_cl_genesis_data.star"
)

REQUIRED_FILES = [
    "config.yaml",
    "genesis.ssz",
    "genesis.json",
    "deposit_contract.txt",
    "deposit_contract_block.txt",
    "deposit_contract_block_hash.txt",
    "bootstrap_nodes.txt",
]

OPTIONAL_FILES = [
    "enodes.txt",
    "el_enrs.txt",
]

FETCH_SCRIPT = """set -e
mkdir -p /network-configs
cd /network-configs
for f in {1}; do
    curl -fsSL --retry 5 -o "$f" "{0}/$f"
done
for f in {2}; do
    curl -fsSL --retry 5 -o "$f" "{0}/$f" 2>/dev/null || [ $? -eq 22 ]
done
grep -v '^[[:space:]]*$' bootstrap_nodes.txt | sed 's/^/- /' > bootstrap_nodes.yaml
printf 0x%s "$(dd if=genesis.ssz bs=8 skip=1 count=4 2>/dev/null | od -An -v -tx1 | tr -d '[:space:]')" > genesis_validators_root.txt
cat genesis_validators_root.txt"""


def launch(plan, network, global_tolerations=[], global_node_selectors={}):
    el_cl_genesis_data_uuid = plan.run_sh(
        name="fetch-devnet-genesis-data",
        description="Fetching network configs from the devnet's config server",
        run=FETCH_SCRIPT.format(
            "https://config.{0}.ethpandaops.io/metadata".format(network),
            " ".join(REQUIRED_FILES),
            " ".join(OPTIONAL_FILES),
        ),
        store=[StoreSpec(src="/network-configs/", name="el_cl_genesis_data")],
        tolerations=shared_utils.get_tolerations(global_tolerations=global_tolerations),
        node_selectors=global_node_selectors,
    )
    genesis_validators_root = el_cl_genesis_data_uuid.output

    el_cl_data = el_cl_genesis_data.new_el_cl_genesis_data(
        el_cl_genesis_data_uuid.files_artifacts[0],
        genesis_validators_root,
    )
    final_genesis_timestamp = shared_utils.read_genesis_timestamp_from_config(
        plan, el_cl_genesis_data_uuid.files_artifacts[0]
    )
    network_id = shared_utils.read_genesis_network_id_from_config(
        plan, el_cl_genesis_data_uuid.files_artifacts[0]
    )
    validator_data = None
    return el_cl_data, final_genesis_timestamp, network_id, validator_data
