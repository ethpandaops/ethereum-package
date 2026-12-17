shared_utils = import_module("../shared_utils/shared_utils.star")
el_cl_genesis_data = import_module(
    "../prelaunch_data_generator/el_cl_genesis/el_cl_genesis_data.star"
)

DEVNET_CONFIG_FILES = [
    "config.yaml",
    "genesis.ssz",
    "genesis.json",
    "genesis_validators_root.txt",
    "deposit_contract.txt",
    "deposit_contract_block.txt",
    "deposit_contract_block_hash.txt",
    "bootstrap_nodes.txt",
    "enodes.txt",
]


def launch(plan, network, repo, global_tolerations=[], global_node_selectors={}):
    if repo == "":
        el_cl_genesis_data_uuid = plan.run_sh(
            name="fetch-devnet-genesis-data",
            description="Fetching network configs from the devnet's config server",
            run="""set -e
mkdir -p /network-configs
cd /network-configs
for f in {1}; do
    curl -fsSL --retry 5 -o "$f" "{0}/$f"
done
cat genesis_validators_root.txt""".format(
                shared_utils.calculate_devnet_config_url(network),
                " ".join(DEVNET_CONFIG_FILES),
            ),
            store=[StoreSpec(src="/network-configs/", name="el_cl_genesis_data")],
            tolerations=shared_utils.get_tolerations(
                global_tolerations=global_tolerations
            ),
            node_selectors=global_node_selectors,
        )
        genesis_validators_root = el_cl_genesis_data_uuid.output
    else:
        url = shared_utils.calculate_devnet_url(network, repo)
        el_cl_genesis_uuid = plan.upload_files(
            src=url,
            name="el_cl_genesis",
        )
        el_cl_genesis_data_uuid = plan.run_sh(
            name="move-genesis-data",
            description="Creating network configs",
            run="mkdir -p /network-configs/ && mv /opt/* /network-configs/",
            store=[StoreSpec(src="/network-configs/", name="el_cl_genesis_data")],
            files={"/opt": el_cl_genesis_uuid},
            tolerations=shared_utils.get_tolerations(
                global_tolerations=global_tolerations
            ),
            node_selectors=global_node_selectors,
        )
        genesis_validators_root = read_file(url + "/genesis_validators_root.txt")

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
