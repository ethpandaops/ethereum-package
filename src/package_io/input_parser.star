constants = import_module("./constants.star")
shared_utils = import_module("../shared_utils/shared_utils.star")
genesis_constants = import_module(
    "../prelaunch_data_generator/genesis_constants/genesis_constants.star"
)

sanity_check = import_module("./sanity_check.star")

DEFAULT_EL_IMAGES = {
    "geth": "ethereum/client-go:latest",
    "erigon": "erigontech/erigon:latest",
    "nethermind": "ethpandaops/nethermind:master",
    "besu": "ethpandaops/besu:main",
    "reth": "ethpandaops/reth:main",
    "ethereumjs": "ethpandaops/ethereumjs:master",
    "nimbus": "statusim/nimbus-eth1:master",
    "ethrex": "ethpandaops/ethrex:main",
}

DEFAULT_CL_IMAGES = {
    "lighthouse": "sigp/lighthouse:latest",
    "teku": "consensys/teku:latest",
    "nimbus": "ethpandaops/nimbus-eth2:unstable",
    "prysm": "offchainlabs/prysm-beacon-chain:stable",
    "lodestar": "chainsafe/lodestar:latest",
    "grandine": "sifrai/grandine:stable",
    "consensoor": "ethpandaops/consensoor:main",
    "caplin": "ethpandaops/caplin:main",
    "silver": "ethpandaops/silver:main",
    "ethlambda": "ghcr.io/lambdaclass/ethlambda:unstable",
}

DEFAULT_CL_IMAGES_MINIMAL = {
    "lighthouse": "ethpandaops/lighthouse:unstable",
    "teku": "ethpandaops/teku:master",
    "nimbus": "ethpandaops/nimbus-eth2:unstable-minimal",
    "prysm": "ethpandaops/prysm-beacon-chain:develop-minimal",
    "lodestar": "ethpandaops/lodestar:unstable",
    "grandine": "ethpandaops/grandine:develop-minimal",
    "consensoor": "ethpandaops/consensoor:main",
    "caplin": "ethpandaops/caplin:main",
    "ethlambda": "ghcr.io/lambdaclass/ethlambda:unstable",
}

DEFAULT_VC_IMAGES = {
    "lighthouse": "sigp/lighthouse:latest",
    "lodestar": "chainsafe/lodestar:latest",
    "nimbus": "ethpandaops/nimbus-validator-client:unstable",
    "prysm": "offchainlabs/prysm-validator:stable",
    "teku": "consensys/teku:latest",
    "grandine": "sifrai/grandine:stable",
    "vero": "ghcr.io/serenita-org/vero:latest",
    "consensoor": "ethpandaops/consensoor:main",
    "ethlambda": "ghcr.io/lambdaclass/ethlambda:unstable",
}

DEFAULT_VC_IMAGES_MINIMAL = {
    "lighthouse": "ethpandaops/lighthouse:unstable",
    "lodestar": "ethpandaops/lodestar:unstable",
    "nimbus": "ethpandaops/nimbus-validator-client:unstable-minimal",
    "prysm": "ethpandaops/prysm-validator:develop-minimal",
    "teku": "ethpandaops/teku:master",
    "grandine": "ethpandaops/grandine:develop-minimal",
    "vero": "ghcr.io/serenita-org/vero:latest",
    "consensoor": "ethpandaops/consensoor:main",
    "ethlambda": "ghcr.io/lambdaclass/ethlambda:unstable",
}

DEFAULT_REMOTE_SIGNER_IMAGES = {
    "web3signer": "consensys/web3signer:latest",
}

# MEV Params
MEV_BOOST_PORT = 18550

DEFAULT_ADDITIONAL_SERVICES = []

ATTR_TO_BE_SKIPPED_AT_ROOT = (
    "network_params",
    "participants",
    "mev_params",
    "blockscout_params",
    "dora_params",
    "checkpointz_params",
    "docker_cache_params",
    "assertoor_params",
    "prometheus_params",
    "grafana_params",
    "tempo_params",
    "tx_fuzz_params",
    "rakoon_params",
    "xatu_sentry_params",
    "xatu_params",
    "port_publisher",
    "spamoor_params",
    "disruptoor_params",
    "snooper_params",
    "slashoor_params",
    "bootnodoor_params",
    "mempool_bridge_params",
    "zkboost_params",
    "buildoor_params",
    "ethereum_genesis_generator_params",
    "state_actor_params",
    "trueblocks_params",
    "fast_forward",
)


def input_parser(plan, input_args):
    sanity_check.sanity_check(plan, input_args)
    result = parse_network_params(plan, input_args)
    # add default eth2 input params
    result["blockscout_params"] = get_default_blockscout_params()
    result["dora_params"] = get_default_dora_params()
    result["checkpointz_params"] = get_default_checkpointz_params()
    result["docker_cache_params"] = get_default_docker_cache_params()
    result["mev_params"] = get_default_mev_params(
        result.get("mev_type"), result["network_params"]["preset"]
    )
    if (
        result["network_params"]["network"] == constants.NETWORK_NAME.kurtosis
        or constants.NETWORK_NAME.shadowfork in result["network_params"]["network"]
    ):
        result["additional_services"] = DEFAULT_ADDITIONAL_SERVICES
    else:
        result["additional_services"] = []
    result["tx_fuzz_params"] = get_default_tx_fuzz_params()
    result["rakoon_params"] = get_default_rakoon_params()
    result["disable_peer_scoring"] = False
    result["grafana_params"] = get_default_grafana_params()
    result["assertoor_params"] = get_default_assertoor_params()
    result["prometheus_params"] = get_default_prometheus_params()
    result["tempo_params"] = get_default_tempo_params()
    result["xatu_sentry_params"] = get_default_xatu_sentry_params()
    result["xatu_params"] = get_default_xatu_params()
    result["persistent"] = False
    result["parallel_keystore_generation"] = False
    result["global_tolerations"] = []
    result["global_node_selectors"] = {}
    result["port_publisher"] = get_port_publisher_params("default")
    result["snooper_params"] = get_default_snooper_params()
    result["spamoor_params"] = get_default_spamoor_params()
    result["disruptoor_params"] = get_default_disruptoor_params()
    result["slashoor_params"] = get_default_slashoor_params()
    result["mempool_bridge_params"] = get_default_mempool_bridge_params()
    result["zkboost_params"] = get_default_zkboost_params()
    result["buildoor_params"] = get_default_buildoor_params()
    result["trueblocks_params"] = get_default_trueblocks_params()

    if constants.NETWORK_NAME.shadowfork in result["network_params"]["network"]:
        shadow_base = result["network_params"]["network"].split("-shadowfork")[0]
        result["network_params"][
            "deposit_contract_address"
        ] = constants.DEPOSIT_CONTRACT_ADDRESS[shadow_base]

    for attr in input_args:
        value = input_args[attr]
        # if its inserted we use the value inserted
        if attr not in ATTR_TO_BE_SKIPPED_AT_ROOT and attr in input_args:
            result[attr] = value
        # custom eth2 attributes config
        elif attr == "blockscout_params":
            for sub_attr in input_args["blockscout_params"]:
                sub_value = input_args["blockscout_params"][sub_attr]
                result["blockscout_params"][sub_attr] = sub_value
        elif attr == "dora_params":
            for sub_attr in input_args["dora_params"]:
                sub_value = input_args["dora_params"][sub_attr]
                result["dora_params"][sub_attr] = sub_value
        elif attr == "docker_cache_params":
            for sub_attr in input_args["docker_cache_params"]:
                sub_value = input_args["docker_cache_params"][sub_attr]
                result["docker_cache_params"][sub_attr] = sub_value
        elif attr == "mev_params":
            for sub_attr in input_args["mev_params"]:
                sub_value = input_args["mev_params"][sub_attr]
                result["mev_params"][sub_attr] = sub_value
        elif attr == "tx_fuzz_params":
            for sub_attr in input_args["tx_fuzz_params"]:
                sub_value = input_args["tx_fuzz_params"][sub_attr]
                result["tx_fuzz_params"][sub_attr] = sub_value
        elif attr == "rakoon_params":
            for sub_attr in input_args["rakoon_params"]:
                sub_value = input_args["rakoon_params"][sub_attr]
                result["rakoon_params"][sub_attr] = sub_value
        elif attr == "assertoor_params":
            for sub_attr in input_args["assertoor_params"]:
                sub_value = input_args["assertoor_params"][sub_attr]
                result["assertoor_params"][sub_attr] = sub_value
        elif attr == "prometheus_params":
            for sub_attr in input_args["prometheus_params"]:
                sub_value = input_args["prometheus_params"][sub_attr]
                result["prometheus_params"][sub_attr] = sub_value
        elif attr == "grafana_params":
            for sub_attr in input_args["grafana_params"]:
                sub_value = input_args["grafana_params"][sub_attr]
                result["grafana_params"][sub_attr] = sub_value
        elif attr == "tempo_params":
            for sub_attr in input_args["tempo_params"]:
                sub_value = input_args["tempo_params"][sub_attr]
                result["tempo_params"][sub_attr] = sub_value
        elif attr == "xatu_sentry_params":
            for sub_attr in input_args["xatu_sentry_params"]:
                sub_value = input_args["xatu_sentry_params"][sub_attr]
                result["xatu_sentry_params"][sub_attr] = sub_value
        elif attr == "xatu_params":
            for sub_attr in input_args["xatu_params"]:
                sub_value = input_args["xatu_params"][sub_attr]
                result["xatu_params"][sub_attr] = sub_value
        elif attr == "port_publisher":
            result["port_publisher"] = get_port_publisher_params("user", input_args)
        elif attr == "snooper_params":
            for sub_attr in input_args["snooper_params"]:
                sub_value = input_args["snooper_params"][sub_attr]
                result["snooper_params"][sub_attr] = sub_value
        elif attr == "spamoor_params":
            for sub_attr in input_args["spamoor_params"]:
                sub_value = input_args["spamoor_params"][sub_attr]
                result["spamoor_params"][sub_attr] = sub_value
        elif attr == "disruptoor_params":
            for sub_attr in input_args["disruptoor_params"]:
                sub_value = input_args["disruptoor_params"][sub_attr]
                result["disruptoor_params"][sub_attr] = sub_value
        elif attr == "slashoor_params":
            for sub_attr in input_args["slashoor_params"]:
                sub_value = input_args["slashoor_params"][sub_attr]
                result["slashoor_params"][sub_attr] = sub_value
        elif attr == "mempool_bridge_params":
            for sub_attr in input_args["mempool_bridge_params"]:
                sub_value = input_args["mempool_bridge_params"][sub_attr]
                result["mempool_bridge_params"][sub_attr] = sub_value
        elif attr == "bootnodoor_params":
            for sub_attr in input_args["bootnodoor_params"]:
                sub_value = input_args["bootnodoor_params"][sub_attr]
                result["bootnodoor_params"][sub_attr] = sub_value
        elif attr == "ethereum_genesis_generator_params":
            for sub_attr in input_args["ethereum_genesis_generator_params"]:
                sub_value = input_args["ethereum_genesis_generator_params"][sub_attr]
                result["ethereum_genesis_generator_params"][sub_attr] = sub_value
        elif attr == "state_actor_params":
            for sub_attr in input_args["state_actor_params"]:
                sub_value = input_args["state_actor_params"][sub_attr]
                if sub_attr == "images":
                    result["state_actor_params"]["images"].update(sub_value)
                else:
                    result["state_actor_params"][sub_attr] = sub_value
        elif attr == "checkpointz_params":
            for sub_attr in input_args["checkpointz_params"]:
                sub_value = input_args["checkpointz_params"][sub_attr]
                result["checkpointz_params"][sub_attr] = sub_value
        elif attr == "zkboost_params":
            for sub_attr in input_args["zkboost_params"]:
                sub_value = input_args["zkboost_params"][sub_attr]
                result["zkboost_params"][sub_attr] = sub_value
        elif attr == "buildoor_params":
            for sub_attr in input_args["buildoor_params"]:
                sub_value = input_args["buildoor_params"][sub_attr]
                result["buildoor_params"][sub_attr] = sub_value
        elif attr == "trueblocks_params":
            for sub_attr in input_args["trueblocks_params"]:
                sub_value = input_args["trueblocks_params"][sub_attr]
                if sub_attr == "scrape":
                    for k, v in sub_value.items():
                        result["trueblocks_params"]["scrape"][k] = v
                else:
                    result["trueblocks_params"][sub_attr] = sub_value

    if (
        "xatu" in result["additional_services"]
        and result["network_params"]["preset"] == "minimal"
    ):
        fail(
            "The xatu additional service does not support the minimal preset, use network_params.preset: mainnet or remove xatu from additional_services"
        )

    if (
        "xatu" in result["additional_services"]
        and result["xatu_sentry_params"]["xatu_server_addr"]
        == get_default_xatu_sentry_params()["xatu_server_addr"]
    ):
        result["xatu_sentry_params"]["xatu_server_addr"] = constants.XATU_SERVER_ADDR

    enabled_port_publisher_groups = [
        group
        for group, group_params in result["port_publisher"].items()
        if type(group_params) == "dict" and group_params.get("enabled")
    ]
    exposed_ports = []
    if (
        len(
            [
                group
                for group in enabled_port_publisher_groups
                if group in ("el", "cl", "other")
            ]
        )
        > 0
    ):
        exposed_ports.append("P2P ports (TCP/UDP/QUIC discovery and torrent)")
    if (
        len(enabled_port_publisher_groups) > 0
        and "nginx" in result["additional_services"]
    ):
        exposed_ports.append("the nginx network-config port")
    if len(exposed_ports) > 0:
        plan.print(
            "WARNING: port_publisher is enabled for {0}. Published on all host interfaces (0.0.0.0) at fixed port numbers, and reachable from the network, including the internet if this host has a public IP: {1}. All other ports are published on 127.0.0.1 only.".format(
                ", ".join(enabled_port_publisher_groups),
                " and ".join(exposed_ports),
            )
        )

    if result.get("snooper_enabled"):
        plan.print(
            "DEPRECATION WARNING: 'snooper_enabled' is deprecated, use 'snooper_params.enabled' instead"
        )
        result["snooper_params"]["enabled"] = True

    if result.get("disable_peer_scoring"):
        result = enrich_disable_peer_scoring(result)

    if result.get("mev_type") == constants.BUILDOOR_MEV_TYPE:
        plan.print(
            "DEPRECATION WARNING: mev_type: buildoor (single shared builder) is "
            + "deprecated and will be dropped after the gloas fork. Use the "
            + "buildoor_params.instances config instead, which spins up dedicated "
            + "buildoor builders wired to specific participants."
        )

    if result.get("mev_type") in (
        constants.MOCK_MEV_TYPE,
        constants.FLASHBOTS_MEV_TYPE,
        constants.MEV_RS_MEV_TYPE,
        constants.COMMIT_BOOST_MEV_TYPE,
        constants.HELIX_MEV_TYPE,
        constants.BUILDOOR_MEV_TYPE,
    ):
        result = enrich_mev_extra_params(
            result,
            constants.MEV_BOOST_SERVICE_NAME_PREFIX,
            constants.MEV_BOOST_PORT,
            result.get("mev_type"),
        )
    elif result.get("mev_type") == None:
        pass
    else:
        fail(
            "Unsupported MEV type: {0}, please use 'mock', 'flashbots', 'mev-rs', 'commit-boost', 'helix' or 'buildoor' type".format(
                result.get("mev_type")
            )
        )

    # Per-participant buildoor builders. buildoor is an additional_service: it is
    # only spun up when "buildoor" is in additional_services. Its targeting is
    # configured (independently of the participants) via buildoor_params.instances
    # ([{participant, count}]); a builder is independent of the network - it reads
    # one participant's CL/EL and, in ePBS, gossips bids to all.
    buildoor_enabled = constants.BUILDOOR_SERVICE_NAME in result["additional_services"]
    buildoor_instances = result["buildoor_params"]["instances"]
    if buildoor_instances and not buildoor_enabled:
        fail(
            "buildoor_params.instances is set but 'buildoor' is not in additional_services. "
            + "Add 'buildoor' to additional_services to spin it up."
        )
    if buildoor_enabled:
        if result.get("mev_type") != None:
            fail(
                "additional_services buildoor cannot be combined with a global mev_type ({0}). ".format(
                    result.get("mev_type")
                )
                + "Use additional_services: [buildoor] with buildoor_params.instances for dedicated "
                + "per-participant builders, or mev_type: buildoor for a single shared builder, but not both."
            )
        # Default to a single builder on the first participant when none configured.
        if not buildoor_instances:
            buildoor_instances = [{"participant": 1, "count": 1}]
            result["buildoor_params"]["instances"] = buildoor_instances
        seen_buildoor_participants = {}
        for instance in buildoor_instances:
            participant_num = instance["participant"]
            if (
                type(participant_num) != "int"
                or participant_num < 1
                or participant_num > len(result["participants"])
            ):
                fail(
                    "buildoor_params.instances participant must be a 1-based participant index between 1 and {0}, got {1}.".format(
                        len(result["participants"]),
                        participant_num,
                    )
                )
            if participant_num in seen_buildoor_participants:
                fail(
                    "buildoor_params.instances has duplicate entries for participant {0}; use a single entry with the desired count.".format(
                        participant_num
                    )
                )
            seen_buildoor_participants[participant_num] = True
            # count is optional and defaults to a single builder per entry.
            instance_count = instance.get("count", 1)
            if type(instance_count) != "int" or instance_count < 1:
                fail(
                    "buildoor_params.instances count for participant {0} must be an integer >= 1, got {1}.".format(
                        participant_num,
                        instance_count,
                    )
                )
            # Optional per-instance image override (A/B testing). When omitted the
            # instance falls back to buildoor_params.image.
            if (
                instance.get("image", None) != None
                and type(instance["image"]) != "string"
            ):
                fail(
                    "buildoor_params.instances image for participant {0} must be a string, got {1}.".format(
                        participant_num,
                        instance["image"],
                    )
                )
        # Each buildoor instance is its own builder, onboarded after genesis via
        # its lifecycle deposit (buildoor_params.lifecycle) rather than registered
        # at genesis. So no genesis builder registration is needed and gloas does
        # not have to be at genesis - buildoor works with gloas at any epoch. Its
        # builder keys are derived at indices after any genesis builders (see
        # main.star) to avoid colliding with validator/genesis-builder keys.
        result = enrich_buildoor_per_participant(result)

    if (
        result["mev_params"].get("mev_builder_subsidy") != 0
        and result["network_params"].get("prefunded_accounts") == {}
    ):
        fail(
            'mev_builder_subsidy is not 0 but prefunded_accounts is empty, please provide a prefunded account for the builder. Example: prefunded_accounts: \'{"0xb9e79D19f651a941757b35830232E7EFC77E1c79": {"balance": "100000ETH"}}\''
        )

    if result["network_params"].get("force_snapshot_sync") and not result["persistent"]:
        fail(
            "network_params.force_snapshot_sync is enabled but persistent is false, please set persistent to true, otherwise the snapshot won't be able to be kept for the run"
        )
    if "shadowfork" in result["network_params"]["network"] and not result["persistent"]:
        fail(
            "shadowfork networks require persistent to be true, otherwise the snapshot won't be able to be kept for the run"
        )

    # Check for shadowfork + archive mode and unsupported client + archive mode combinations
    is_shadowfork = "shadowfork" in result["network_params"]["network"]
    unsupported_archive_clients = ["ethrex", "ethereumjs", "nimbus"]

    for idx, participant in enumerate(result["participants"]):
        el_type = participant["el_type"]
        el_storage_type = participant["el_storage_type"]

        # Check if shadowfork is enabled with archive mode
        if is_shadowfork and el_storage_type == "archive":
            fail(
                "Participant {0} (el_type={1}): Archive mode (el_storage_type='archive') is not supported with shadowfork networks. Shadowfork fetches an existing database which may have a different storage type.".format(
                    idx, el_type
                )
            )

        # Check if client doesn't support archive mode
        if el_type in unsupported_archive_clients and el_storage_type == "archive":
            fail(
                "Participant {0}: {1} does not support archive mode (el_storage_type='archive'). Please remove the el_storage_type setting or use a different EL client.".format(
                    idx, el_type
                )
            )

    if result["docker_cache_params"]["enabled"]:
        docker_cache_image_override(plan, result)
    else:
        plan.print("Docker cache is disabled")

    # Handle global nat_exit_ip setting - if set, apply to all service groups
    if result["port_publisher"]["nat_exit_ip"] != "KURTOSIS_IP_ADDR_PLACEHOLDER":
        global_nat_exit_ip = result["port_publisher"]["nat_exit_ip"]
        if global_nat_exit_ip == "auto":
            global_nat_exit_ip = get_public_ip(
                plan, result["global_tolerations"], result["global_node_selectors"]
            )
            result["port_publisher"]["nat_exit_ip"] = global_nat_exit_ip

        # Set all service groups to use the global value
        for service_group in [
            "el",
            "cl",
            "vc",
            "remote_signer",
            "additional_services",
            "mev",
            "other",
        ]:
            result["port_publisher"][service_group]["nat_exit_ip"] = global_nat_exit_ip
    else:
        # Auto-detect public IP for each service group that has nat_exit_ip set to "auto"
        public_ip = None
        for service_group in [
            "el",
            "cl",
            "vc",
            "remote_signer",
            "additional_services",
            "mev",
            "other",
        ]:
            if result["port_publisher"][service_group]["nat_exit_ip"] == "auto":
                if public_ip == None:
                    public_ip = get_public_ip(
                        plan,
                        result["global_tolerations"],
                        result["global_node_selectors"],
                    )
                result["port_publisher"][service_group]["nat_exit_ip"] = public_ip

    if "prometheus_grafana" in result["additional_services"]:
        plan.print(
            "prometheus_grafana in no longer supported, please use 'prometheus' and 'grafana' instead in the additional_services field"
        )
        if (
            "grafana" in result["additional_services"]
            or "prometheus" in result["additional_services"]
        ):
            fail(
                "Please do not define 'grafana' or 'prometheus' in the additional_services field when 'prometheus_grafana' is used to launch both"
            )

    if (
        "mev_type" == constants.MOCK_MEV_TYPE
        and input_args["participants"][0]["cl_type"] != constants.CL_TYPE.lighthouse
    ):
        fail(
            "Mock mev is only supported if the first participant is lighthouse client, please use a different client or set mev_type to 'flashbots', 'mev-rs' or 'commit-boost' or make the first participant lighthouse"
        )

    if result["network_params"]["fulu_fork_epoch"] != 0:
        for bpo_key in [
            "bpo_1_epoch",
            "bpo_2_epoch",
            "bpo_3_epoch",
            "bpo_4_epoch",
            "bpo_5_epoch",
        ]:
            if (
                result["network_params"][bpo_key]
                < result["network_params"]["fulu_fork_epoch"]
            ):
                fail(
                    "fulu_fork_epoch is not at genesis ({0}), but {1} ({2}) is scheduled before it. BPO forks require Fulu, so when Fulu is not at genesis you must explicitly set every bpo_*_epoch to an epoch >= fulu_fork_epoch, or to {3} to disable the BPO.".format(
                        result["network_params"]["fulu_fork_epoch"],
                        bpo_key,
                        result["network_params"][bpo_key],
                        constants.FAR_FUTURE_EPOCH,
                    )
                )
    if (
        result["network_params"]["bpo_2_epoch"]
        < result["network_params"]["bpo_1_epoch"]
    ):
        result["network_params"]["bpo_2_epoch"] = result["network_params"][
            "bpo_1_epoch"
        ]
        plan.print(
            "BPO 2 epoch adjusted to BPO 1 epoch {0}".format(
                result["network_params"]["bpo_1_epoch"]
            )
        )
    if (
        result["network_params"]["bpo_3_epoch"]
        < result["network_params"]["bpo_2_epoch"]
    ):
        result["network_params"]["bpo_3_epoch"] = result["network_params"][
            "bpo_2_epoch"
        ]
        plan.print(
            "BPO 3 epoch adjusted to BPO 2 epoch {0}".format(
                result["network_params"]["bpo_2_epoch"]
            )
        )
    if (
        result["network_params"]["bpo_4_epoch"]
        < result["network_params"]["bpo_3_epoch"]
    ):
        result["network_params"]["bpo_4_epoch"] = result["network_params"][
            "bpo_3_epoch"
        ]
        plan.print(
            "BPO 4 epoch adjusted to BPO 3 epoch {0}".format(
                result["network_params"]["bpo_3_epoch"]
            )
        )
    if (
        result["network_params"]["bpo_5_epoch"]
        < result["network_params"]["bpo_4_epoch"]
    ):
        result["network_params"]["bpo_5_epoch"] = result["network_params"][
            "bpo_4_epoch"
        ]
        plan.print(
            "BPO 5 epoch adjusted to BPO 4 epoch {0}".format(
                result["network_params"]["bpo_4_epoch"]
            )
        )

    if (
        "gas_limit_schedule" not in (input_args.get("network_params") or {})
        and result["network_params"]["gloas_fork_epoch"] != constants.FAR_FUTURE_EPOCH
    ):
        result["network_params"]["gas_limit_schedule"] = [
            {
                "epoch": result["network_params"]["gloas_fork_epoch"],
                "gas_limit": 200000000,
            }
        ]

    for entry in result["network_params"]["gas_limit_schedule"]:
        if type(entry) != "dict" or sorted(entry.keys()) != ["epoch", "gas_limit"]:
            fail(
                "gas_limit_schedule entries must be objects with exactly 'epoch' and 'gas_limit' keys, got: {0}".format(
                    entry
                )
            )
        if type(entry["epoch"]) != "int" or type(entry["gas_limit"]) != "int":
            fail(
                "gas_limit_schedule 'epoch' and 'gas_limit' must be integers, got: {0}".format(
                    entry
                )
            )
        if entry["epoch"] < result["network_params"]["gloas_fork_epoch"]:
            fail(
                "gas_limit_schedule entry at epoch {0} is scheduled before gloas_fork_epoch ({1}). The gas limit schedule requires Gloas, since the CL only drives the gas limit post-Gloas — schedule every entry at an epoch >= gloas_fork_epoch.".format(
                    entry["epoch"],
                    result["network_params"]["gloas_fork_epoch"],
                )
            )

    state_actor_params = result["state_actor_params"]
    if not state_actor_params["enabled"] and (
        state_actor_params["target_size"] != ""
        or state_actor_params["spec"].get("entities")
    ):
        plan.print(
            "WARNING: state_actor_params.target_size and spec are ignored, since state_actor_params.enabled is false"
        )
    if state_actor_params["enabled"]:
        if result["network_params"]["network"] != constants.NETWORK_NAME.kurtosis:
            fail("state_actor_params is only supported on the kurtosis network")
        # Every writer must produce the same state, and state-actor seeds a 0
        # seed from the clock
        if type(state_actor_params["seed"]) != "int" or state_actor_params["seed"] == 0:
            fail(
                "state_actor_params.seed must be a non-zero integer, got: {0}".format(
                    state_actor_params["seed"]
                )
            )
        for participant in result["participants"]:
            # CL-only participants have no EL database to write
            if participant["el_type"] == constants.EL_TYPE.none:
                continue
            if participant["el_type"] not in state_actor_params["images"]:
                fail(
                    "state_actor_params does not support el_type {0}: state-actor writes databases for {1}".format(
                        participant["el_type"],
                        sorted(state_actor_params["images"].keys()),
                    )
                )
            if (
                participant["el_type"] == constants.EL_TYPE.besu
                and participant["el_storage_type"] == "archive"
            ):
                fail(
                    "state_actor_params does not support besu with el_storage_type archive: state-actor writes Bonsai, not Forest"
                )
        # state-actor writes a Prague, Osaka or Amsterdam genesis block; later
        # forks are scheduled through the chain config.
        if result["network_params"]["electra_fork_epoch"] != 0:
            fail(
                "state_actor_params requires electra_fork_epoch 0, since state-actor writes a Prague, Osaka or Amsterdam genesis"
            )
        if result["network_params"]["heze_fork_epoch"] == 0:
            fail(
                "state_actor_params cannot start the chain at heze_fork_epoch: state-actor writes a Prague, Osaka or Amsterdam genesis, so schedule the fork at a later epoch"
            )

    if result["network_params"]["fulu_fork_epoch"] != constants.FAR_FUTURE_EPOCH:
        has_supernodes = False
        has_node_with_128_plus_validators = False
        num_perfect_peerdas_participants = 0
        for participant in result["participants"]:
            num_perfect_peerdas_participants += 1
            if participant.get("supernode", False):
                has_supernodes = True
            if participant.get("validator_count", 0) >= 128:
                has_node_with_128_plus_validators = True

        if result["network_params"]["perfect_peerdas_enabled"]:
            if num_perfect_peerdas_participants < 16:
                fail(
                    "perfect_peerdas_enabled is true (this is a unique test if you don't know what it does, consider removing it) but the number of participants ({0}) is less than 16. Please set the number of participants to at least 16.".format(
                        str(num_perfect_peerdas_participants)
                    )
                )

        if (
            not has_supernodes
            and not has_node_with_128_plus_validators
            and not result["network_params"]["perfect_peerdas_enabled"]
            and (
                result["network_params"]["network"] == constants.NETWORK_NAME.kurtosis
                or "shadowfork" in result["network_params"]["network"]
            )
        ):
            fail(
                "Fulu fork is enabled (epoch: {0}) but no supernodes are configured, no nodes have 128 or more validators, and perfect_peerdas_enabled is not enabled. Either configure a supernode, ensure at least one node has 128+ validators, or enable perfect_peerdas_enabled in network_params with 16 participants.".format(
                    str(result["network_params"]["fulu_fork_epoch"])
                )
            )

    if "zkboost" in result["additional_services"]:
        if "RUST_LOG" not in result["zkboost_params"]["env"]:
            result["zkboost_params"]["env"]["RUST_LOG"] = "info,zkboost=debug"

        # Validate zkvm configurations
        valid_proof_types = [
            "ethrex-openvm",
            "ethrex-sp1",
            "ethrex-zisk",
            "reth-openvm",
            "reth-sp1",
            "reth-zisk",
            "zesu-zisk",
            "nimbus-sp1",
            "nimbus-zisk",
            "nethermind-sp1",
            "nethermind-zisk",
            "zilkworm-sp1",
            "zesu-openvm",
            "zesu-sp1",
            "reth-pico",
        ]
        effective_zkvms = []
        effective_ere_zkvms_by_proof_type = {}
        for instance_idx, instance in enumerate(result["zkboost_params"]["instances"]):
            instance_zkvms = instance.get("zkvms", result["zkboost_params"]["zkvms"])
            instance_proof_types = []
            for zkvm_idx, zkvm in enumerate(instance_zkvms):
                proof_type = zkvm.get("proof_type")
                if proof_type in instance_proof_types:
                    fail(
                        "zkboost_params.instances[{0}].zkvms[{1}]: duplicate proof_type '{2}' in instance '{3}'".format(
                            instance_idx,
                            zkvm_idx,
                            proof_type,
                            instance.get("name", str(instance_idx)),
                        )
                    )
                instance_proof_types.append(proof_type)
                effective_zkvms.append((instance_idx, zkvm_idx, zkvm))
                if (
                    zkvm.get("kind") == "ere"
                    and "endpoint" not in zkvm
                    and proof_type not in effective_ere_zkvms_by_proof_type
                ):
                    effective_ere_zkvms_by_proof_type[proof_type] = zkvm

        for inst_idx, zkvm_idx, zkvm in effective_zkvms:
            kind = zkvm.get("kind")
            proof_type = zkvm.get("proof_type")
            zkvm_path = "zkboost_params.instances[{0}].zkvms[{1}]".format(
                inst_idx, zkvm_idx
            )

            if kind not in ["ere", "cluster", "mock"]:
                fail(
                    "{0}: unsupported kind '{1}', please use 'ere', 'cluster', or 'mock'".format(
                        zkvm_path, kind
                    )
                )

            if proof_type not in valid_proof_types:
                fail(
                    "{0}: unsupported proof_type '{1}', please use one of: {2}".format(
                        zkvm_path, proof_type, ", ".join(valid_proof_types)
                    )
                )

            # Default proof_timeout_secs to 3/4 of slot duration (minimum 1 second)
            default_proof_timeout = max(
                1, result["network_params"]["slot_duration_ms"] * 3 // 4000
            )
            zkvm["proof_timeout_secs"] = zkvm.get(
                "proof_timeout_secs", default_proof_timeout
            )
            if zkvm["proof_timeout_secs"] <= 0:
                fail(
                    "{0}: proof_timeout_secs must be > 0, got {1}".format(
                        zkvm_path, zkvm["proof_timeout_secs"]
                    )
                )

            # Default mock proving time to 1/2 of slot duration, below the default proof timeout
            if kind == "mock" and "mock_proving_time" not in zkvm:
                zkvm["mock_proving_time"] = {
                    "kind": "constant",
                    "ms": result["network_params"]["slot_duration_ms"] // 2,
                }

            if kind == "cluster":
                if zkvm.get("endpoint", "") == "":
                    fail("{0}: cluster zkvm requires 'endpoint'".format(zkvm_path))
                if proof_type.split("-")[-1] not in ["zisk", "openvm"]:
                    fail(
                        "{0}: cluster zkvm supports only zisk and openvm proof types".format(
                            zkvm_path
                        )
                    )

        _validate_ere_gpu_config(effective_ere_zkvms_by_proof_type.values())

    if (
        "bootnodoor" not in result["additional_services"]
        and result["participants"][0]["el_type"] == constants.EL_TYPE.none
    ):
        fail(
            "First participant cannot have el_type=None without bootnodoor enabled. The first participant acts as the bootnode for the network. Either enable bootnodoor in additional_services or use a real EL client (geth, reth, nethermind, etc.) for the first participant."
        )

    if (
        "mempool_bridge" in result["additional_services"]
        and result["network_params"]["network"] not in constants.PUBLIC_NETWORKS
        and constants.NETWORK_NAME.shadowfork not in result["network_params"]["network"]
    ):
        fail(
            "Mempool bridge is enabled but network is not mainnet, sepolia, hoodi or shadowfork, please set network to mainnet, sepolia, hoodi or shadowfork"
        )

    apache_deprecation_warning = False
    if result.get("apache_port") != None and "nginx_port" not in input_args:
        result["nginx_port"] = result["apache_port"]
        apache_deprecation_warning = True
    if "additional_services" in result and "apache" in result["additional_services"]:
        result["additional_services"] = [
            "nginx" if svc == "apache" else svc for svc in result["additional_services"]
        ]
        apache_deprecation_warning = True
    if apache_deprecation_warning:
        plan.print(
            "WARNING: 'apache' is deprecated and has been removed. "
            + "Use 'nginx' / 'nginx_port' instead; "
            + "your apache settings have been silently routed to nginx."
        )

    if result["network_params"]["heze_fork_epoch"] != constants.FAR_FUTURE_EPOCH:
        if (
            result["network_params"]["gloas_fork_epoch"] == constants.FAR_FUTURE_EPOCH
            or result["network_params"]["heze_fork_epoch"]
            < result["network_params"]["gloas_fork_epoch"]
        ):
            fail(
                "heze_fork_epoch ({0}) requires gloas_fork_epoch ({1}) to be scheduled at or before Heze.".format(
                    result["network_params"]["heze_fork_epoch"],
                    result["network_params"]["gloas_fork_epoch"],
                )
            )
    elif result["network_params"]["frames_enabled"]:
        fail(
            "frames_enabled is true, but heze_fork_epoch is not scheduled ({0}). frames_enabled disables CL Heze while EL activates bogota at heze_fork_epoch, so schedule heze_fork_epoch or set frames_enabled: false.".format(
                constants.FAR_FUTURE_EPOCH
            )
        )

    return struct(
        participants=[
            struct(
                el_type=participant["el_type"],
                el_image=participant["el_image"],
                el_binary_path=participant["el_binary_path"],
                el_log_level=participant["el_log_level"],
                el_storage_type=participant["el_storage_type"],
                el_volume_size=participant["el_volume_size"],
                el_extra_params=participant["el_extra_params"],
                el_extra_mounts=participant["el_extra_mounts"],
                el_devices=participant["el_devices"],
                el_extra_env_vars=participant["el_extra_env_vars"],
                el_extra_labels=participant["el_extra_labels"],
                el_tolerations=participant["el_tolerations"],
                cl_type=participant["cl_type"],
                cl_image=participant["cl_image"],
                cl_binary_path=participant["cl_binary_path"],
                cl_log_level=participant["cl_log_level"],
                cl_volume_size=participant["cl_volume_size"],
                cl_extra_env_vars=participant["cl_extra_env_vars"],
                cl_tolerations=participant["cl_tolerations"],
                use_separate_vc=participant["use_separate_vc"],
                vc_type=participant["vc_type"],
                vc_image=participant["vc_image"],
                vc_binary_path=participant["vc_binary_path"],
                vc_log_level=participant["vc_log_level"],
                vc_tolerations=participant["vc_tolerations"],
                cl_extra_params=participant["cl_extra_params"],
                cl_extra_mounts=participant["cl_extra_mounts"],
                cl_devices=participant["cl_devices"],
                cl_extra_labels=participant["cl_extra_labels"],
                vc_extra_params=participant["vc_extra_params"],
                vc_extra_mounts=participant["vc_extra_mounts"],
                vc_devices=participant["vc_devices"],
                vc_extra_env_vars=participant["vc_extra_env_vars"],
                vc_extra_labels=participant["vc_extra_labels"],
                use_remote_signer=participant["use_remote_signer"],
                remote_signer_type=participant["remote_signer_type"],
                remote_signer_image=participant["remote_signer_image"],
                remote_signer_tolerations=participant["remote_signer_tolerations"],
                remote_signer_extra_env_vars=participant[
                    "remote_signer_extra_env_vars"
                ],
                remote_signer_extra_params=participant["remote_signer_extra_params"],
                remote_signer_extra_labels=participant["remote_signer_extra_labels"],
                builder_network_params=participant["builder_network_params"],
                supernode=participant["supernode"],
                el_min_cpu=participant["el_min_cpu"],
                el_max_cpu=participant["el_max_cpu"],
                el_min_mem=participant["el_min_mem"],
                el_max_mem=participant["el_max_mem"],
                el_force_restart=participant["el_force_restart"],
                cl_min_cpu=participant["cl_min_cpu"],
                cl_max_cpu=participant["cl_max_cpu"],
                cl_min_mem=participant["cl_min_mem"],
                cl_max_mem=participant["cl_max_mem"],
                cl_force_restart=participant["cl_force_restart"],
                vc_min_cpu=participant["vc_min_cpu"],
                vc_max_cpu=participant["vc_max_cpu"],
                vc_min_mem=participant["vc_min_mem"],
                vc_max_mem=participant["vc_max_mem"],
                vc_force_restart=participant["vc_force_restart"],
                remote_signer_min_cpu=participant["remote_signer_min_cpu"],
                remote_signer_max_cpu=participant["remote_signer_max_cpu"],
                remote_signer_min_mem=participant["remote_signer_min_mem"],
                remote_signer_max_mem=participant["remote_signer_max_mem"],
                validator_count=participant["validator_count"],
                tolerations=participant["tolerations"],
                node_selectors=participant["node_selectors"],
                snooper_enabled=participant["snooper_enabled"],
                count=participant["count"],
                ethereum_metrics_exporter_enabled=participant[
                    "ethereum_metrics_exporter_enabled"
                ],
                xatu_sentry_enabled=participant["xatu_sentry_enabled"],
                prometheus_config=struct(
                    scrape_interval=participant["prometheus_config"]["scrape_interval"],
                    labels=participant["prometheus_config"]["labels"],
                ),
                blobber_enabled=participant["blobber_enabled"],
                blobber_extra_params=participant["blobber_extra_params"],
                blobber_image=participant["blobber_image"],
                keymanager_enabled=participant["keymanager_enabled"],
                vc_beacon_node_indices=participant["vc_beacon_node_indices"],
                checkpoint_sync_enabled=(
                    participant["checkpoint_sync_enabled"]
                    if participant["checkpoint_sync_enabled"] != None
                    else result["checkpoint_sync_enabled"]
                ),
                skip_start=participant["skip_start"],
                ff_role=participant["ff_role"],
                ff_run=participant["ff_run"],
            )
            for participant in result["participants"]
        ],
        network_params=struct(
            preregistered_validator_keys_mnemonic=result["network_params"][
                "preregistered_validator_keys_mnemonic"
            ],
            preregistered_validator_count=result["network_params"][
                "preregistered_validator_count"
            ],
            builder_keys_mnemonic=result["network_params"]["builder_keys_mnemonic"],
            num_validator_keys_per_node=result["network_params"][
                "num_validator_keys_per_node"
            ],
            network_id=result["network_params"]["network_id"],
            deposit_contract_address=result["network_params"][
                "deposit_contract_address"
            ],
            seconds_per_slot=result["network_params"]["seconds_per_slot"],
            slot_duration_ms=result["network_params"]["slot_duration_ms"],
            genesis_delay=result["network_params"]["genesis_delay"],
            genesis_time=result["network_params"]["genesis_time"],
            genesis_gaslimit=result["network_params"]["genesis_gaslimit"],
            max_per_epoch_activation_churn_limit=result["network_params"][
                "max_per_epoch_activation_churn_limit"
            ],
            churn_limit_quotient=result["network_params"]["churn_limit_quotient"],
            confirmation_byzantine_threshold=result["network_params"][
                "confirmation_byzantine_threshold"
            ],
            ejection_balance=result["network_params"]["ejection_balance"],
            eth1_follow_distance=result["network_params"]["eth1_follow_distance"],
            altair_fork_epoch=result["network_params"]["altair_fork_epoch"],
            bellatrix_fork_epoch=result["network_params"]["bellatrix_fork_epoch"],
            capella_fork_epoch=result["network_params"]["capella_fork_epoch"],
            deneb_fork_epoch=result["network_params"]["deneb_fork_epoch"],
            electra_fork_epoch=result["network_params"]["electra_fork_epoch"],
            fulu_fork_epoch=result["network_params"]["fulu_fork_epoch"],
            gloas_fork_epoch=result["network_params"]["gloas_fork_epoch"],
            heze_fork_epoch=result["network_params"]["heze_fork_epoch"],
            frames_enabled=result["network_params"]["frames_enabled"],
            network=result["network_params"]["network"],
            min_validator_withdrawability_delay=result["network_params"][
                "min_validator_withdrawability_delay"
            ],
            min_builder_withdrawability_delay=result["network_params"][
                "min_builder_withdrawability_delay"
            ],
            deploy_eip8282_contracts=result["network_params"][
                "deploy_eip8282_contracts"
            ],
            deploy_eip8483_contracts=result["network_params"][
                "deploy_eip8483_contracts"
            ],
            shard_committee_period=result["network_params"]["shard_committee_period"],
            attestation_due_bps_gloas=result["network_params"][
                "attestation_due_bps_gloas"
            ],
            aggregate_due_bps_gloas=result["network_params"]["aggregate_due_bps_gloas"],
            sync_message_due_bps_gloas=result["network_params"][
                "sync_message_due_bps_gloas"
            ],
            contribution_due_bps_gloas=result["network_params"][
                "contribution_due_bps_gloas"
            ],
            payload_due_bps=result["network_params"]["payload_due_bps"],
            payload_attestation_due_bps=result["network_params"][
                "payload_attestation_due_bps"
            ],
            network_sync_base_url=result["network_params"]["network_sync_base_url"],
            force_snapshot_sync=result["network_params"]["force_snapshot_sync"],
            shadowfork_block_height=result["network_params"]["shadowfork_block_height"],
            shadowfork_download_timeout=result["network_params"][
                "shadowfork_download_timeout"
            ],
            samples_per_slot=result["network_params"]["samples_per_slot"],
            custody_requirement=result["network_params"]["custody_requirement"],
            max_blobs_per_block_electra=result["network_params"][
                "max_blobs_per_block_electra"
            ],
            target_blobs_per_block_electra=result["network_params"][
                "target_blobs_per_block_electra"
            ],
            max_request_blocks_deneb=result["network_params"][
                "max_request_blocks_deneb"
            ],
            base_fee_update_fraction_electra=result["network_params"][
                "base_fee_update_fraction_electra"
            ],
            bpo_1_epoch=result["network_params"]["bpo_1_epoch"],
            bpo_1_max_blobs=result["network_params"]["bpo_1_max_blobs"],
            bpo_1_target_blobs=result["network_params"]["bpo_1_target_blobs"],
            bpo_1_base_fee_update_fraction=result["network_params"][
                "bpo_1_base_fee_update_fraction"
            ],
            bpo_2_epoch=result["network_params"]["bpo_2_epoch"],
            bpo_2_max_blobs=result["network_params"]["bpo_2_max_blobs"],
            bpo_2_target_blobs=result["network_params"]["bpo_2_target_blobs"],
            bpo_2_base_fee_update_fraction=result["network_params"][
                "bpo_2_base_fee_update_fraction"
            ],
            bpo_3_epoch=result["network_params"]["bpo_3_epoch"],
            bpo_3_max_blobs=result["network_params"]["bpo_3_max_blobs"],
            bpo_3_target_blobs=result["network_params"]["bpo_3_target_blobs"],
            bpo_3_base_fee_update_fraction=result["network_params"][
                "bpo_3_base_fee_update_fraction"
            ],
            bpo_4_epoch=result["network_params"]["bpo_4_epoch"],
            bpo_4_max_blobs=result["network_params"]["bpo_4_max_blobs"],
            bpo_4_target_blobs=result["network_params"]["bpo_4_target_blobs"],
            bpo_4_base_fee_update_fraction=result["network_params"][
                "bpo_4_base_fee_update_fraction"
            ],
            bpo_5_epoch=result["network_params"]["bpo_5_epoch"],
            bpo_5_max_blobs=result["network_params"]["bpo_5_max_blobs"],
            bpo_5_target_blobs=result["network_params"]["bpo_5_target_blobs"],
            bpo_5_base_fee_update_fraction=result["network_params"][
                "bpo_5_base_fee_update_fraction"
            ],
            preset=result["network_params"]["preset"],
            additional_preloaded_contracts=result["network_params"][
                "additional_preloaded_contracts"
            ],
            additional_mnemonics=result["network_params"]["additional_mnemonics"],
            shuffle_genesis_validators=result["network_params"][
                "shuffle_genesis_validators"
            ],
            builder_count=result["network_params"]["builder_count"],
            builder_balance=result["network_params"]["builder_balance"],
            devnet_repo=result["network_params"]["devnet_repo"],
            prefunded_accounts=result["network_params"]["prefunded_accounts"],
            max_payload_size=result["network_params"]["max_payload_size"],
            perfect_peerdas_enabled=result["network_params"]["perfect_peerdas_enabled"],
            gas_limit=result["network_params"]["gas_limit"],
            gas_limit_schedule=result["network_params"]["gas_limit_schedule"],
            withdrawal_type=result["network_params"]["withdrawal_type"],
            withdrawal_address=result["network_params"]["withdrawal_address"],
            validator_balance=result["network_params"]["validator_balance"],
            min_epochs_for_data_column_sidecars_requests=result["network_params"][
                "min_epochs_for_data_column_sidecars_requests"
            ],
        ),
        mev_params=(
            struct(
                mev_relay_image=result["mev_params"]["mev_relay_image"],
                mev_builder_image=result["mev_params"]["mev_builder_image"],
                mev_builder_cl_image=result["mev_params"]["mev_builder_cl_image"],
                mev_builder_extra_data=result["mev_params"]["mev_builder_extra_data"],
                mev_builder_subsidy=result["mev_params"]["mev_builder_subsidy"],
                mev_boost_image=result["mev_params"]["mev_boost_image"],
                mev_boost_args=result["mev_params"]["mev_boost_args"],
                mev_relay_api_extra_args=result["mev_params"][
                    "mev_relay_api_extra_args"
                ],
                mev_relay_api_extra_env_vars=result["mev_params"][
                    "mev_relay_api_extra_env_vars"
                ],
                mev_relay_housekeeper_extra_args=result["mev_params"][
                    "mev_relay_housekeeper_extra_args"
                ],
                mev_relay_housekeeper_extra_env_vars=result["mev_params"][
                    "mev_relay_housekeeper_extra_env_vars"
                ],
                mev_relay_website_extra_args=result["mev_params"][
                    "mev_relay_website_extra_args"
                ],
                mev_relay_website_extra_env_vars=result["mev_params"][
                    "mev_relay_website_extra_env_vars"
                ],
                mev_builder_extra_args=result["mev_params"]["mev_builder_extra_args"],
                mev_builder_cl_extra_params=result["mev_params"][
                    "mev_builder_cl_extra_params"
                ],
                mev_builder_prometheus_config=result["mev_params"][
                    "mev_builder_prometheus_config"
                ],
                mock_mev_image=result["mev_params"]["mock_mev_image"],
                launch_adminer=result["mev_params"]["launch_adminer"],
                run_multiple_relays=result["mev_params"]["run_multiple_relays"],
                helix_relay_image=result["mev_params"]["helix_relay_image"],
                commit_boost_config=result["mev_params"].get("commit_boost_config", ""),
            )
            if result["mev_params"]
            else None
        ),
        blockscout_params=struct(
            image=result["blockscout_params"]["image"],
            verif_image=result["blockscout_params"]["verif_image"],
            frontend_image=result["blockscout_params"]["frontend_image"],
            env=result["blockscout_params"]["env"],
        ),
        checkpointz_params=struct(
            image=result["checkpointz_params"]["image"],
        ),
        dora_params=struct(
            image=result["dora_params"]["image"],
            env=result["dora_params"]["env"],
        ),
        docker_cache_params=struct(
            enabled=result["docker_cache_params"]["enabled"],
            url=result["docker_cache_params"]["url"],
            dockerhub_prefix=result["docker_cache_params"]["dockerhub_prefix"],
            github_prefix=result["docker_cache_params"]["github_prefix"],
            google_prefix=result["docker_cache_params"]["google_prefix"],
        ),
        tx_fuzz_params=struct(
            image=result["tx_fuzz_params"]["image"],
            tx_fuzz_extra_args=result["tx_fuzz_params"]["tx_fuzz_extra_args"],
        ),
        rakoon_params=struct(
            image=result["rakoon_params"]["image"],
            tx_type=result["rakoon_params"]["tx_type"],
            workers=result["rakoon_params"]["workers"],
            batch_size=result["rakoon_params"]["batch_size"],
            seed=result["rakoon_params"]["seed"],
            fuzzing=result["rakoon_params"]["fuzzing"],
            poll_interval=result["rakoon_params"]["poll_interval"],
            extra_args=result["rakoon_params"]["extra_args"],
        ),
        prometheus_params=struct(
            storage_tsdb_retention_time=result["prometheus_params"][
                "storage_tsdb_retention_time"
            ],
            storage_tsdb_retention_size=result["prometheus_params"][
                "storage_tsdb_retention_size"
            ],
            min_cpu=result["prometheus_params"]["min_cpu"],
            max_cpu=result["prometheus_params"]["max_cpu"],
            min_mem=result["prometheus_params"]["min_mem"],
            max_mem=result["prometheus_params"]["max_mem"],
            image=result["prometheus_params"]["image"],
        ),
        grafana_params=struct(
            additional_dashboards=result["grafana_params"]["additional_dashboards"],
            min_cpu=result["grafana_params"]["min_cpu"],
            max_cpu=result["grafana_params"]["max_cpu"],
            min_mem=result["grafana_params"]["min_mem"],
            max_mem=result["grafana_params"]["max_mem"],
            image=result["grafana_params"]["image"],
        ),
        tempo_params=struct(
            min_cpu=result["tempo_params"]["min_cpu"],
            max_cpu=result["tempo_params"]["max_cpu"],
            min_mem=result["tempo_params"]["min_mem"],
            max_mem=result["tempo_params"]["max_mem"],
            image=result["tempo_params"]["image"],
        ),
        nginx_port=result["nginx_port"],
        assertoor_params=struct(
            image=result["assertoor_params"]["image"],
            run_stability_check=result["assertoor_params"]["run_stability_check"],
            run_block_proposal_check=result["assertoor_params"][
                "run_block_proposal_check"
            ],
            run_lifecycle_test=result["assertoor_params"]["run_lifecycle_test"],
            run_transaction_test=result["assertoor_params"]["run_transaction_test"],
            run_blob_transaction_test=result["assertoor_params"][
                "run_blob_transaction_test"
            ],
            run_opcodes_transaction_test=result["assertoor_params"][
                "run_opcodes_transaction_test"
            ],
            tests=result["assertoor_params"]["tests"],
        ),
        spamoor_params=struct(
            image=result["spamoor_params"]["image"],
            min_cpu=result["spamoor_params"]["min_cpu"],
            max_cpu=result["spamoor_params"]["max_cpu"],
            min_mem=result["spamoor_params"]["min_mem"],
            max_mem=result["spamoor_params"]["max_mem"],
            spammers=result["spamoor_params"]["spammers"],
            extra_args=result["spamoor_params"]["extra_args"],
            start_chainload=result["spamoor_params"]["start_chainload"],
            start_fuzzing=result["spamoor_params"]["start_fuzzing"],
            defaults=result["spamoor_params"]["defaults"],
        ),
        disruptoor_params=struct(
            image=result["disruptoor_params"]["image"],
            min_cpu=result["disruptoor_params"]["min_cpu"],
            max_cpu=result["disruptoor_params"]["max_cpu"],
            min_mem=result["disruptoor_params"]["min_mem"],
            max_mem=result["disruptoor_params"]["max_mem"],
            log_level=result["disruptoor_params"]["log_level"],
            log_format=result["disruptoor_params"]["log_format"],
            config=result["disruptoor_params"]["config"],
            partitions=result["disruptoor_params"]["partitions"],
            shaping=result["disruptoor_params"]["shaping"],
            extra_args=result["disruptoor_params"]["extra_args"],
        ),
        slashoor_params=struct(
            image=result["slashoor_params"]["image"],
            min_cpu=result["slashoor_params"]["min_cpu"],
            max_cpu=result["slashoor_params"]["max_cpu"],
            min_mem=result["slashoor_params"]["min_mem"],
            max_mem=result["slashoor_params"]["max_mem"],
            extra_args=result["slashoor_params"]["extra_args"],
            log_level=result["slashoor_params"]["log_level"],
            beacon_timeout=result["slashoor_params"]["beacon_timeout"],
            max_epochs_to_keep=result["slashoor_params"]["max_epochs_to_keep"],
            detector_enabled=result["slashoor_params"]["detector_enabled"],
            proposer_enabled=result["slashoor_params"]["proposer_enabled"],
            submitter_enabled=result["slashoor_params"]["submitter_enabled"],
            submitter_dry_run=result["slashoor_params"]["submitter_dry_run"],
            dora_enabled=result["slashoor_params"]["dora_enabled"],
            dora_url=result["slashoor_params"]["dora_url"],
            dora_scan_on_startup=result["slashoor_params"]["dora_scan_on_startup"],
            backfill_slots=result["slashoor_params"]["backfill_slots"],
        ),
        mempool_bridge_params=struct(
            image=result["mempool_bridge_params"]["image"],
            source_enodes=result["mempool_bridge_params"]["source_enodes"],
            mode=result["mempool_bridge_params"]["mode"],
            log_level=result["mempool_bridge_params"]["log_level"],
            send_concurrency=result["mempool_bridge_params"]["send_concurrency"],
            polling_interval=result["mempool_bridge_params"]["polling_interval"],
            retry_interval=result["mempool_bridge_params"]["retry_interval"],
        ),
        additional_services=result["additional_services"],
        wait_for_finalization=result["wait_for_finalization"],
        global_log_level=result["global_log_level"],
        mev_type=result["mev_type"],
        snooper_enabled=result["snooper_enabled"],
        snooper_params=struct(
            enabled=result["snooper_params"]["enabled"],
            image=result["snooper_params"]["image"],
            extra_args=result["snooper_params"]["extra_args"],
            extra_env_vars=result["snooper_params"]["extra_env_vars"],
        ),
        ethereum_metrics_exporter_enabled=result["ethereum_metrics_exporter_enabled"],
        xatu_sentry_enabled=result["xatu_sentry_enabled"],
        parallel_keystore_generation=result["parallel_keystore_generation"],
        disable_peer_scoring=result["disable_peer_scoring"],
        persistent=result["persistent"],
        xatu_params=struct(
            image=result["xatu_params"]["image"],
            clickhouse_image=result["xatu_params"]["clickhouse_image"],
            cannon_enabled=result["xatu_params"]["cannon_enabled"],
            cannon_el_enabled=result["xatu_params"]["cannon_el_enabled"],
            cannon_el_image=result["xatu_params"]["cannon_el_image"],
            mimicry_enabled=result["xatu_params"]["mimicry_enabled"],
            discovery_enabled=result["xatu_params"]["discovery_enabled"],
            relay_monitor_enabled=result["xatu_params"]["relay_monitor_enabled"],
        ),
        xatu_sentry_params=struct(
            xatu_sentry_image=result["xatu_sentry_params"]["xatu_sentry_image"],
            xatu_server_addr=result["xatu_sentry_params"]["xatu_server_addr"],
            xatu_server_headers=result["xatu_sentry_params"]["xatu_server_headers"],
            beacon_subscriptions=result["xatu_sentry_params"]["beacon_subscriptions"],
            xatu_server_tls=result["xatu_sentry_params"]["xatu_server_tls"],
        ),
        global_tolerations=result["global_tolerations"],
        global_node_selectors=result["global_node_selectors"],
        keymanager_enabled=result["keymanager_enabled"],
        extra_files=result.get("extra_files", {}),
        checkpoint_sync_enabled=result["checkpoint_sync_enabled"],
        checkpoint_sync_url=result["checkpoint_sync_url"],
        ethereum_genesis_generator_params=struct(
            image=result["ethereum_genesis_generator_params"]["image"],
            extra_env=result["ethereum_genesis_generator_params"]["extra_env"],
        ),
        state_actor_params=struct(
            enabled=result["state_actor_params"]["enabled"],
            images=result["state_actor_params"]["images"],
            target_size=result["state_actor_params"]["target_size"],
            spec=result["state_actor_params"]["spec"],
            seed=result["state_actor_params"]["seed"],
            extra_args=result["state_actor_params"]["extra_args"],
        ),
        port_publisher=struct(
            nat_exit_ip=result["port_publisher"]["nat_exit_ip"],
            cl_enabled=result["port_publisher"]["cl"]["enabled"],
            cl_public_port_start=result["port_publisher"]["cl"]["public_port_start"],
            cl_nat_exit_ip=result["port_publisher"]["cl"]["nat_exit_ip"],
            el_enabled=result["port_publisher"]["el"]["enabled"],
            el_public_port_start=result["port_publisher"]["el"]["public_port_start"],
            el_nat_exit_ip=result["port_publisher"]["el"]["nat_exit_ip"],
            vc_enabled=result["port_publisher"]["vc"]["enabled"],
            vc_public_port_start=result["port_publisher"]["vc"]["public_port_start"],
            vc_nat_exit_ip=result["port_publisher"]["vc"]["nat_exit_ip"],
            remote_signer_enabled=result["port_publisher"]["remote_signer"]["enabled"],
            remote_signer_public_port_start=result["port_publisher"]["remote_signer"][
                "public_port_start"
            ],
            remote_signer_nat_exit_ip=result["port_publisher"]["remote_signer"][
                "nat_exit_ip"
            ],
            additional_services_enabled=result["port_publisher"]["additional_services"][
                "enabled"
            ],
            additional_services_public_port_start=result["port_publisher"][
                "additional_services"
            ]["public_port_start"],
            additional_services_nat_exit_ip=result["port_publisher"][
                "additional_services"
            ]["nat_exit_ip"],
            mev_enabled=result["port_publisher"]["mev"]["enabled"],
            mev_public_port_start=result["port_publisher"]["mev"]["public_port_start"],
            mev_nat_exit_ip=result["port_publisher"]["mev"]["nat_exit_ip"],
            other_enabled=result["port_publisher"]["other"]["enabled"],
            other_public_port_start=result["port_publisher"]["other"][
                "public_port_start"
            ],
            other_nat_exit_ip=result["port_publisher"]["other"]["nat_exit_ip"],
        ),
        bootnodoor_params=struct(
            image=result["bootnodoor_params"]["image"],
            min_cpu=result["bootnodoor_params"]["min_cpu"],
            max_cpu=result["bootnodoor_params"]["max_cpu"],
            min_mem=result["bootnodoor_params"]["min_mem"],
            max_mem=result["bootnodoor_params"]["max_mem"],
            separate_keys=result["bootnodoor_params"]["separate_keys"],
            extra_args=result["bootnodoor_params"]["extra_args"],
        ),
        zkboost_params=struct(
            image=result["zkboost_params"]["image"],
            dashboard_enabled="grafana" in result["additional_services"]
            or "prometheus_grafana" in result["additional_services"],
            instances=result["zkboost_params"]["instances"],
            zkvms=result["zkboost_params"]["zkvms"],
            env=result["zkboost_params"]["env"],
        ),
        buildoor_params=struct(
            image=result["buildoor_params"]["image"],
            extra_args=result["buildoor_params"]["extra_args"],
            builder_api=result["buildoor_params"]["builder_api"],
            epbs_builder=result["buildoor_params"]["epbs_builder"],
            lifecycle=result["buildoor_params"]["lifecycle"],
            instances=[
                struct(
                    participant=instance["participant"],
                    count=instance.get("count", 1),
                    # Optional per-instance image override (A/B testing). None =>
                    # fall back to buildoor_params.image at launch time.
                    image=instance.get("image", None),
                )
                for instance in result["buildoor_params"]["instances"]
            ],
        ),
        fast_forward=result["fast_forward"],
        trueblocks_params=struct(
            image=result["trueblocks_params"]["image"],
            config_version=result["trueblocks_params"]["config_version"],
            target_rpc_url=result["trueblocks_params"]["target_rpc_url"],
            target_index=result["trueblocks_params"]["target_index"],
            scrape=struct(
                apps_per_chunk=result["trueblocks_params"]["scrape"]["apps_per_chunk"],
                snap_to_grid=result["trueblocks_params"]["scrape"]["snap_to_grid"],
                first_snap=result["trueblocks_params"]["scrape"]["first_snap"],
                unripe_dist=result["trueblocks_params"]["scrape"]["unripe_dist"],
            ),
            env=result["trueblocks_params"]["env"],
        ),
    )


def _validate_ere_gpu_config(zkvms):
    services_using_count = []
    gpu_device_usage = {}  # device_id -> proof_type

    for zkvm in zkvms:
        if zkvm.get("kind") != "ere":
            continue

        proof_type = zkvm.get("proof_type")
        gpu_cfg = zkvm.get("gpu", {})
        count = gpu_cfg.get("count", 0)
        device_ids = gpu_cfg.get("device_ids", [])
        has_gpu = len(device_ids) > 0 or count > 0

        # Check: ere requires GPU
        # Pre-built ere-server images are CUDA-enabled and require GPU for proving.
        if not has_gpu:
            fail(
                "proof_type '{0}' has kind=ere but no GPU configured. ".format(
                    proof_type
                )
                + "ere-server requires GPU for proving. "
                + "Either add gpu.device_ids or gpu.count, or set endpoint to connect to a running ere-server."
            )

        # Check: GPU device_id overlap
        for device_id in device_ids:
            if device_id in gpu_device_usage:
                fail(
                    "GPU device '{0}' is used by multiple ere entries: '{1}' and '{2}'. ".format(
                        device_id, gpu_device_usage[device_id], proof_type
                    )
                    + "Each ere-server requires exclusive GPU access."
                )
            gpu_device_usage[device_id] = proof_type

        if count > 0 and len(device_ids) == 0:
            services_using_count.append(proof_type)

    # Check: Multiple services using gpu.count without device_ids
    if len(services_using_count) > 1:
        fail(
            "Multiple ere services specify gpu.count without gpu.device_ids: [{0}]. ".format(
                ", ".join(services_using_count)
            )
            + "Docker assigns GPUs from the same pool when gpu.count is used, so all services "
            + "requesting GPUs this way will receive the same device(s). "
            + "Use gpu.device_ids to explicitly assign distinct GPU(s) to each service instead "
            + '(e.g. gpu: {{device_ids: ["0"]}} and gpu: {{device_ids: ["1"]}}).'
        )


def parse_network_params(plan, input_args):
    result = default_input_args(input_args)
    if input_args.get("network_params", {}).get("preset") == "minimal":
        result["network_params"] = default_minimal_network_params()

    # Ensure we handle matrix participants before standard participants are handled.
    if "participants_matrix" in input_args:
        participants = []

        el_matrix = []
        if "el" in input_args["participants_matrix"]:
            el_matrix = input_args["participants_matrix"]["el"]
        cl_matrix = []
        if "cl" in input_args["participants_matrix"]:
            cl_matrix = input_args["participants_matrix"]["cl"]
        vc_matrix = []
        if "vc" in input_args["participants_matrix"]:
            vc_matrix = input_args["participants_matrix"]["vc"]
        remote_signer_matrix = []
        if "remote_signer" in input_args["participants_matrix"]:
            remote_signer_matrix = input_args["participants_matrix"]["remote_signer"]
        count = input_args["participants_matrix"].get("count", 1)

        for el in el_matrix:
            for cl in cl_matrix:
                for vc in vc_matrix if vc_matrix else [{}]:
                    for remote_signer in (
                        remote_signer_matrix if remote_signer_matrix else [{}]
                    ):
                        for _ in range(count):
                            participant = {k: v for k, v in el.items()}
                            for k, v in cl.items():
                                participant[k] = v
                            for k, v in vc.items():
                                participant[k] = v
                            for k, v in remote_signer.items():
                                participant[k] = v
                            # Defining a remote_signer matrix entry implies using it.
                            if remote_signer:
                                participant["use_remote_signer"] = True
                            participants.append(participant)

        if "participants" in input_args:
            input_args["participants"].extend(participants)
        else:
            input_args["participants"] = participants

    for attr in input_args:
        value = input_args[attr]
        # if its inserted we use the value inserted
        if attr not in ATTR_TO_BE_SKIPPED_AT_ROOT:
            result[attr] = value
        elif attr == "network_params":
            for sub_attr in input_args["network_params"]:
                sub_value = input_args["network_params"][sub_attr]
                result["network_params"][sub_attr] = sub_value

            # Apply 2/3 ratio for BPO max and target blobs
            for bpo_num in range(1, 6):  # BPO 1 through 5
                max_key = "bpo_{}_max_blobs".format(bpo_num)
                target_key = "bpo_{}_target_blobs".format(bpo_num)

                max_set = bool(input_args["network_params"].get(max_key))
                target_set = bool(input_args["network_params"].get(target_key))
                if max_set and not target_set:
                    result["network_params"][target_key] = int(
                        result["network_params"][max_key] * 2.0 / 3.0 + 0.5
                    )
                elif target_set and not max_set:
                    result["network_params"][max_key] = int(
                        result["network_params"][target_key] * 3.0 / 2.0 + 0.5
                    )

        elif attr == "participants":
            participants = []
            for participant in input_args["participants"]:
                new_participant = default_participant()
                for sub_attr, sub_value in participant.items():
                    # if the value is set in input we set it in participant
                    new_participant[sub_attr] = sub_value
                for _ in range(0, new_participant["count"]):
                    participant_copy = deep_copy_participant(new_participant)
                    participants.append(participant_copy)
            result["participants"] = participants

    # When GLOAS is scheduled, default the gas limits to 200M unless the user set them explicitly.
    if result["network_params"]["gloas_fork_epoch"] != constants.FAR_FUTURE_EPOCH:
        user_network_params = input_args.get("network_params", {})
        if "genesis_gaslimit" not in user_network_params:
            result["network_params"]["genesis_gaslimit"] = 200000000
        if "gas_limit" not in user_network_params:
            result["network_params"]["gas_limit"] = 200000000

    if "snooper_params" in input_args:
        for sub_attr in input_args["snooper_params"]:
            result["snooper_params"][sub_attr] = input_args["snooper_params"][sub_attr]

    fast_forward_params = get_default_fast_forward_params()
    for key, value in input_args.get("fast_forward", {}).items():
        fast_forward_params[key] = value
    result["fast_forward"] = resolve_fast_forward(
        fast_forward_params,
        result["network_params"],
        struct(
            **(
                get_default_docker_cache_params()
                | input_args.get("docker_cache_params", {})
            )
        ),
    )

    # Only the deep-reorg playbook removes the runs partition, so without assertoor the runs stay apart for good and
    # the second run's validator clients never start.
    if result["fast_forward"].runs != None and "assertoor" not in result.get(
        "additional_services", []
    ):
        fail(
            "fast_forward.runs needs assertoor in additional_services: its deep-reorg playbook heals the partition"
        )

    # An appended MEV builder participant has no ff_run label, so its beacon node would sit outside the partition and
    # bridge the two runs.
    if result["fast_forward"].runs != None and result.get("mev_type") not in (
        None,
        constants.MOCK_MEV_TYPE,
        constants.BUILDOOR_MEV_TYPE,
    ):
        fail(
            "fast_forward.runs does not support mev_type {0}: its builder participant would bridge the partition".format(
                result.get("mev_type")
            )
        )

    total_participant_count = 0
    actual_num_validators = 0
    xatu_service_enabled = "xatu" in input_args.get("additional_services", [])
    # validation of the above defaults
    for index, participant in enumerate(result["participants"]):
        el_type = participant["el_type"]
        if el_type == None or el_type in ("None", "null", "Null"):
            participant["el_type"] = constants.EL_TYPE.none
            el_type = constants.EL_TYPE.none
        if result["fast_forward"].enabled:
            apply_fast_forward_participant_defaults(participant)
        apply_ff_run_defaults(participant, index, result["fast_forward"])
        cl_type = participant["cl_type"]
        vc_type = participant["vc_type"]
        remote_signer_type = participant["remote_signer_type"]

        if (
            cl_type in (constants.CL_TYPE.nimbus)
            and (result["network_params"]["seconds_per_slot"] < 12)
            and result["network_params"]["preset"] == "mainnet"
        ):
            fail(
                "nimbus can't be run with slot times below 12 seconds with "
                + result["network_params"]["preset"]
                + " preset"
            )

        if (
            cl_type in (constants.CL_TYPE.nimbus)
            and (result["network_params"]["seconds_per_slot"] != 6)
            and result["network_params"]["preset"] == "minimal"
        ):
            fail(
                "nimbus can't be run with slot times different than 6 seconds with "
                + result["network_params"]["preset"]
                + " preset"
            )

        el_image = participant["el_image"]
        if el_image == "" and el_type != constants.EL_TYPE.none:
            # Get devnet-modified images if network contains 'devnet'
            effective_el_images = get_devnet_modified_images(
                result["network_params"]["network"], DEFAULT_EL_IMAGES
            )
            default_image = effective_el_images.get(el_type, "")
            if default_image == "":
                fail(
                    "{0} received an empty image name and we don't have a default for it".format(
                        el_type
                    )
                )
            participant["el_image"] = default_image

        cl_image = participant["cl_image"]
        if cl_image == "":
            if result["network_params"]["preset"] == "minimal":
                # Get devnet-modified images if network contains 'devnet'
                effective_cl_images = get_devnet_modified_images(
                    result["network_params"]["network"], DEFAULT_CL_IMAGES_MINIMAL
                )
                default_image = effective_cl_images.get(cl_type, "")
            else:
                # Get devnet-modified images if network contains 'devnet'
                effective_cl_images = get_devnet_modified_images(
                    result["network_params"]["network"], DEFAULT_CL_IMAGES
                )
                default_image = effective_cl_images.get(cl_type, "")
            if default_image == "":
                fail(
                    "{0} received an empty image name and we don't have a default for it".format(
                        cl_type
                    )
                )
            participant["cl_image"] = default_image

        if participant["use_separate_vc"] == None:
            # Default to false for CL clients that can run validator clients
            # in the same process.
            if (
                cl_type
                in (
                    constants.CL_TYPE.nimbus,
                    constants.CL_TYPE.teku,
                    constants.CL_TYPE.grandine,
                )
                and vc_type == ""
            ):
                participant["use_separate_vc"] = False
            else:
                participant["use_separate_vc"] = True

        if participant["use_remote_signer"] and not participant["use_separate_vc"]:
            fail("`use_remote_signer` requires `use_separate_vc`")

        if vc_type == "":
            # Caplin and silver don't include a built-in VC, default to lighthouse
            if cl_type in (constants.CL_TYPE.caplin, constants.CL_TYPE.silver):
                vc_type = "lighthouse"
            else:
                vc_type = cl_type
            participant["vc_type"] = vc_type

        vc_image = participant["vc_image"]
        if vc_image == "":
            if cl_image == "" or vc_type != cl_type:
                # If the validator client image is also empty, default to the image for the chosen CL client
                if result["network_params"]["preset"] == "minimal":
                    # Get devnet-modified images if network contains 'devnet'
                    effective_vc_images = get_devnet_modified_images(
                        result["network_params"]["network"], DEFAULT_VC_IMAGES_MINIMAL
                    )
                    default_image = effective_vc_images.get(vc_type, "")
                else:
                    # Get devnet-modified images if network contains 'devnet'
                    effective_vc_images = get_devnet_modified_images(
                        result["network_params"]["network"], DEFAULT_VC_IMAGES
                    )
                    default_image = effective_vc_images.get(vc_type, "")
            else:
                if cl_type == "prysm":
                    default_image = cl_image.replace("beacon-chain", "validator")
                elif cl_type == "nimbus":
                    default_image = cl_image.replace(
                        "nimbus-eth2", "nimbus-validator-client"
                    )
                else:
                    default_image = cl_image
            if default_image == "":
                fail(
                    "{0} received an empty image name and we don't have a default for it".format(
                        vc_type
                    )
                )
            participant["vc_image"] = default_image

        remote_signer_image = participant["remote_signer_image"]
        if remote_signer_image == "":
            participant["remote_signer_image"] = DEFAULT_REMOTE_SIGNER_IMAGES.get(
                remote_signer_type, ""
            )

        snooper_enabled = participant["snooper_enabled"]
        if snooper_enabled == None:
            participant["snooper_enabled"] = (
                result["snooper_enabled"] or result["snooper_params"]["enabled"]
            )

        keymanager_enabled = participant["keymanager_enabled"]
        if keymanager_enabled == None:
            participant["keymanager_enabled"] = result["keymanager_enabled"]

        ethereum_metrics_exporter_enabled = participant[
            "ethereum_metrics_exporter_enabled"
        ]
        if ethereum_metrics_exporter_enabled == None:
            participant["ethereum_metrics_exporter_enabled"] = result[
                "ethereum_metrics_exporter_enabled"
            ]

        xatu_sentry_enabled = participant["xatu_sentry_enabled"]
        if xatu_sentry_enabled == None:
            participant["xatu_sentry_enabled"] = (
                result["xatu_sentry_enabled"] or xatu_service_enabled
            )

        blobber_enabled = participant["blobber_enabled"]
        if blobber_enabled:
            # lighthouse, lodestar, prysm, grandine, and ethlambda support blobber
            if participant["cl_type"] not in [
                constants.CL_TYPE.lighthouse,
                constants.CL_TYPE.lodestar,
                constants.CL_TYPE.prysm,
                constants.CL_TYPE.grandine,
                constants.CL_TYPE.ethlambda,
            ]:
                fail(
                    "blobber is not supported for {0} client".format(
                        participant["cl_type"]
                    )
                )
            if participant["vc_type"] == constants.VC_TYPE.ethlambda:
                fail(
                    "blobber is not supported for the ethlambda validator client: blobber answers block production in JSON and ethlambda's validator client only decodes SSZ blocks"
                )

        validator_count = participant["validator_count"]
        if validator_count == None:
            participant["validator_count"] = result["network_params"][
                "num_validator_keys_per_node"
            ]

        actual_num_validators += participant["validator_count"]

        cl_extra_params = participant.get("cl_extra_params", [])
        participant["cl_extra_params"] = cl_extra_params

        vc_extra_params = participant.get("vc_extra_params", [])
        participant["vc_extra_params"] = vc_extra_params

        remote_signer_extra_params = participant.get("remote_signer_extra_params", [])
        participant["remote_signer_extra_params"] = remote_signer_extra_params

        total_participant_count += participant["count"]

    if total_participant_count == 1:
        for index, participant in enumerate(result["participants"]):
            # If there is only one participant, we run lodestar as a single node mode
            if participant["cl_type"] == constants.CL_TYPE.lodestar:
                participant["cl_extra_params"].append("--sync.isSingleNode")
                participant["cl_extra_params"].append(
                    "--network.allowPublishToZeroPeers"
                )

    if result["network_params"]["network_id"].strip() == "":
        fail("network_id is empty or spaces it needs to be of non zero length")

    if result["network_params"]["deposit_contract_address"].strip() == "":
        fail(
            "deposit_contract_address is empty or spaces it needs to be of non zero length"
        )

    if (
        result["network_params"]["network"] == "kurtosis"
        or constants.NETWORK_NAME.shadowfork in result["network_params"]["network"]
    ):
        if (
            result["network_params"]["preregistered_validator_keys_mnemonic"].strip()
            == ""
        ):
            fail(
                "preregistered_validator_keys_mnemonic is empty or spaces it needs to be of non zero length"
            )

    if result["network_params"]["seconds_per_slot"] == 0:
        fail("seconds_per_slot is 0 needs to be > 0 ")

    if result["network_params"]["slot_duration_ms"] < 1000:
        fail(
            "slot_duration_ms is {0}, it needs to be at least 1000 (sub-second slots are not supported)".format(
                result["network_params"]["slot_duration_ms"]
            )
        )

    seconds_per_slot = result["network_params"]["seconds_per_slot"]
    slot_duration_ms = result["network_params"]["slot_duration_ms"]
    preset = result["network_params"]["preset"]

    if preset == "minimal":
        seconds_per_slot_is_set = seconds_per_slot != 6
        slot_duration_ms_is_set = slot_duration_ms != 6000
    else:
        seconds_per_slot_is_set = seconds_per_slot != 12
        slot_duration_ms_is_set = slot_duration_ms != 12000

    # Apply validation logic based on your requirements:
    # One set 8/12000 -> 8/8000
    # Both set incorrectly -> fail
    if seconds_per_slot_is_set and not slot_duration_ms_is_set:
        result["network_params"]["slot_duration_ms"] = seconds_per_slot * 1000
    elif not seconds_per_slot_is_set and slot_duration_ms_is_set:
        result["network_params"]["seconds_per_slot"] = int(slot_duration_ms / 1000)
    else:
        expected_slot_duration_ms = seconds_per_slot * 1000
        if slot_duration_ms != expected_slot_duration_ms:
            fail(
                "seconds_per_slot ({0}) and slot_duration_ms ({1}) are inconsistent. Expected slot_duration_ms to be {2}. Use the same value for both, or only define one of them.".format(
                    seconds_per_slot, slot_duration_ms, expected_slot_duration_ms
                )
            )

    if (
        result["network_params"]["network"] != constants.NETWORK_NAME.kurtosis
        and constants.NETWORK_NAME.shadowfork not in result["network_params"]["network"]
    ):
        for participant in result["participants"]:
            participant["validator_count"] = 0

    if result["network_params"]["preset"] not in ["mainnet", "minimal"]:
        fail(
            "preset "
            + result["network_params"]["preset"]
            + " is not supported, it can only be mainnet or minimal"
        )

    if result["network_params"]["builder_count"] > 0:
        if result["network_params"]["gloas_fork_epoch"] != 0:
            fail(
                "builder_count is {0} but gloas_fork_epoch is {1}. Builders are only supported when gloas_fork_epoch is 0 (GLOAS at genesis).".format(
                    result["network_params"]["builder_count"],
                    result["network_params"]["gloas_fork_epoch"],
                )
            )
        builder_mnemonic_entry = {
            "mnemonic": result["network_params"]["builder_keys_mnemonic"],
            "start": 0,
            "count": result["network_params"]["builder_count"],
            "wd_prefix": "0xB0",
            "wd_address": result["network_params"]["withdrawal_address"],
        }
        if result["network_params"]["builder_balance"] > 0:
            builder_mnemonic_entry["balance"] = int(
                result["network_params"]["builder_balance"] * 1000000000
            )
        result["network_params"]["additional_mnemonics"] = result["network_params"][
            "additional_mnemonics"
        ] + [builder_mnemonic_entry]

    return result


def get_client_log_level_or_default(
    participant_log_level, global_log_level, client_log_levels
):
    log_level = client_log_levels.get(participant_log_level, "")
    if log_level == "":
        log_level = client_log_levels.get(global_log_level, "")
        if log_level == "":
            fail(
                "No participant log level defined, and the client log level has no mapping for global log level '{0}'".format(
                    global_log_level
                )
            )
    return log_level


def get_client_node_selectors(participant_node_selectors, global_node_selectors):
    node_selectors = {}
    node_selectors = participant_node_selectors if participant_node_selectors else {}
    if node_selectors == {}:
        node_selectors = global_node_selectors if global_node_selectors else {}

    return node_selectors


def default_input_args(input_args):
    network_params = default_network_params()
    if "participants_matrix" not in input_args:
        participants = [default_participant()]
    else:
        participants = []

    participants_matrix = []

    if (
        "network_params" in input_args
        and "network" in input_args["network_params"]
        and (
            input_args["network_params"]["network"] in constants.PUBLIC_NETWORKS
            or input_args["network_params"]["network"]
            == constants.NETWORK_NAME.ephemery
            or "devnet" in input_args["network_params"]["network"]
        )
    ):
        checkpoint_sync_enabled = True
    else:
        checkpoint_sync_enabled = False

    return {
        "participants": participants,
        "participants_matrix": participants_matrix,
        "network_params": network_params,
        "extra_files": {},
        "wait_for_finalization": False,
        "global_log_level": "info",
        "snooper_enabled": False,
        "ethereum_metrics_exporter_enabled": False,
        "parallel_keystore_generation": False,
        "disable_peer_scoring": False,
        "persistent": False,
        "mev_type": None,
        "xatu_sentry_enabled": False,
        "apache_port": None,  # backwards-compat: silently mapped to nginx_port
        "nginx_port": 9090,
        "global_tolerations": [],
        "global_node_selectors": {},
        "use_remote_signer": False,
        "keymanager_enabled": False,
        "checkpoint_sync_enabled": checkpoint_sync_enabled,
        "checkpoint_sync_url": "",
        "ethereum_genesis_generator_params": get_default_ethereum_genesis_generator_params(),
        "state_actor_params": get_default_state_actor_params(),
        "port_publisher": {
            "nat_exit_ip": constants.PRIVATE_IP_ADDRESS_PLACEHOLDER,
            "public_port_start": None,
        },
        "snooper_params": get_default_snooper_params(),
        "spamoor_params": get_default_spamoor_params(),
        "disruptoor_params": get_default_disruptoor_params(),
        "bootnodoor_params": get_default_bootnodoor_params(),
    }


def default_network_params():
    return {
        "network": "kurtosis",
        "network_id": "3151908",
        "deposit_contract_address": "0x00000000219ab540356cBB839Cbe05303d7705Fa",
        "seconds_per_slot": 12,
        "slot_duration_ms": 12000,
        "num_validator_keys_per_node": 128,
        "preregistered_validator_keys_mnemonic": constants.DEFAULT_MNEMONIC,
        "preregistered_validator_count": 0,
        "genesis_delay": 20,
        "genesis_time": 0,
        "genesis_gaslimit": 60000000,
        "max_per_epoch_activation_churn_limit": 8,
        "churn_limit_quotient": 65536,
        "confirmation_byzantine_threshold": 25,
        "ejection_balance": 16000000000,
        "eth1_follow_distance": 2048,
        "min_validator_withdrawability_delay": 256,
        "min_builder_withdrawability_delay": 64,
        "deploy_eip8282_contracts": True,
        "deploy_eip8483_contracts": True,
        "shard_committee_period": 256,
        "attestation_due_bps_gloas": 2500,
        "aggregate_due_bps_gloas": 5000,
        "sync_message_due_bps_gloas": 2500,
        "contribution_due_bps_gloas": 5000,
        "payload_due_bps": 5000,
        "payload_attestation_due_bps": 7500,
        "altair_fork_epoch": 0,
        "bellatrix_fork_epoch": 0,
        "capella_fork_epoch": 0,
        "deneb_fork_epoch": 0,
        "electra_fork_epoch": 0,
        "fulu_fork_epoch": 0,
        "gloas_fork_epoch": constants.FAR_FUTURE_EPOCH,
        "heze_fork_epoch": constants.FAR_FUTURE_EPOCH,
        "frames_enabled": False,
        "network_sync_base_url": "https://snapshots.ethpandaops.io/",
        "force_snapshot_sync": False,
        "shadowfork_block_height": "latest",
        "shadowfork_download_timeout": "72h",
        "samples_per_slot": 8,
        "custody_requirement": 4,
        "max_blobs_per_block_electra": 9,
        "target_blobs_per_block_electra": 6,
        "max_request_blocks_deneb": 128,
        "base_fee_update_fraction_electra": 5007716,
        "preset": "mainnet",
        "additional_preloaded_contracts": {},
        "additional_mnemonics": [],
        "shuffle_genesis_validators": False,
        "devnet_repo": "ethpandaops",
        "prefunded_accounts": {},
        "max_payload_size": 10485760,
        "perfect_peerdas_enabled": False,
        "gas_limit": 0,
        "gas_limit_schedule": [],
        "bpo_1_epoch": 0,
        "bpo_1_max_blobs": 15,
        "bpo_1_target_blobs": 10,
        "bpo_1_base_fee_update_fraction": 8346193,
        "bpo_2_epoch": 0,
        "bpo_2_max_blobs": 21,
        "bpo_2_target_blobs": 14,
        "bpo_2_base_fee_update_fraction": 11684671,
        "bpo_3_epoch": 18446744073709551615,
        "bpo_3_max_blobs": 33,
        "bpo_3_target_blobs": 22,
        "bpo_3_base_fee_update_fraction": 0,
        "bpo_4_epoch": 18446744073709551615,
        "bpo_4_max_blobs": 48,
        "bpo_4_target_blobs": 32,
        "bpo_4_base_fee_update_fraction": 0,
        "bpo_5_epoch": 18446744073709551615,
        "bpo_5_max_blobs": 72,
        "bpo_5_target_blobs": 48,
        "bpo_5_base_fee_update_fraction": 0,
        "withdrawal_type": "0x02",
        "withdrawal_address": "0x8943545177806ED17B9F23F0a21ee5948eCaa776",
        "validator_balance": 32,
        "min_epochs_for_data_column_sidecars_requests": 4096,
        "builder_count": 0,
        "builder_balance": 100,
        "builder_keys_mnemonic": constants.DEFAULT_BUILDER_MNEMONIC,
    }


def default_minimal_network_params():
    return {
        "network": "kurtosis",
        "network_id": "3151908",
        "deposit_contract_address": "0x00000000219ab540356cBB839Cbe05303d7705Fa",
        "seconds_per_slot": 6,
        "slot_duration_ms": 6000,
        "num_validator_keys_per_node": 128,
        "preregistered_validator_keys_mnemonic": constants.DEFAULT_MNEMONIC,
        "preregistered_validator_count": 0,
        "genesis_delay": 20,
        "genesis_time": 0,
        "genesis_gaslimit": 60000000,
        "max_per_epoch_activation_churn_limit": 4,
        "churn_limit_quotient": 32,
        "confirmation_byzantine_threshold": 25,
        "ejection_balance": 16000000000,
        "eth1_follow_distance": 16,
        "min_validator_withdrawability_delay": 256,
        "min_builder_withdrawability_delay": 2,
        "deploy_eip8282_contracts": True,
        "deploy_eip8483_contracts": True,
        "shard_committee_period": 64,
        "attestation_due_bps_gloas": 2500,
        "aggregate_due_bps_gloas": 5000,
        "sync_message_due_bps_gloas": 2500,
        "contribution_due_bps_gloas": 5000,
        "payload_due_bps": 5000,
        "payload_attestation_due_bps": 7500,
        "altair_fork_epoch": 0,
        "bellatrix_fork_epoch": 0,
        "capella_fork_epoch": 0,
        "deneb_fork_epoch": 0,
        "electra_fork_epoch": 0,
        "fulu_fork_epoch": 0,
        "gloas_fork_epoch": constants.FAR_FUTURE_EPOCH,
        "heze_fork_epoch": constants.FAR_FUTURE_EPOCH,
        "frames_enabled": False,
        "network_sync_base_url": "https://snapshots.ethpandaops.io/",
        "force_snapshot_sync": False,
        "shadowfork_block_height": "latest",
        "shadowfork_download_timeout": "72h",
        "samples_per_slot": 8,
        "custody_requirement": 4,
        "max_blobs_per_block_electra": 9,
        "target_blobs_per_block_electra": 6,
        "max_request_blocks_deneb": 128,
        "base_fee_update_fraction_electra": 5007716,
        "preset": "minimal",
        "additional_preloaded_contracts": {},
        "additional_mnemonics": [],
        "shuffle_genesis_validators": False,
        "devnet_repo": "ethpandaops",
        "prefunded_accounts": {},
        "max_payload_size": 10485760,
        "perfect_peerdas_enabled": False,
        "gas_limit": 0,
        "gas_limit_schedule": [],
        "bpo_1_epoch": 0,
        "bpo_1_max_blobs": 15,
        "bpo_1_target_blobs": 10,
        "bpo_1_base_fee_update_fraction": 8346193,
        "bpo_2_epoch": 0,
        "bpo_2_max_blobs": 21,
        "bpo_2_target_blobs": 14,
        "bpo_2_base_fee_update_fraction": 11684671,
        "bpo_3_epoch": 18446744073709551615,
        "bpo_3_max_blobs": 33,
        "bpo_3_target_blobs": 22,
        "bpo_3_base_fee_update_fraction": 0,
        "bpo_4_epoch": 18446744073709551615,
        "bpo_4_max_blobs": 48,
        "bpo_4_target_blobs": 32,
        "bpo_4_base_fee_update_fraction": 0,
        "bpo_5_epoch": 18446744073709551615,
        "bpo_5_max_blobs": 72,
        "bpo_5_target_blobs": 48,
        "bpo_5_base_fee_update_fraction": 0,
        "withdrawal_type": "0x02",
        "withdrawal_address": "0x8943545177806ED17B9F23F0a21ee5948eCaa776",
        "validator_balance": 32,
        "min_epochs_for_data_column_sidecars_requests": 4096,
        "builder_count": 0,
        "builder_balance": 100,
        "builder_keys_mnemonic": constants.DEFAULT_BUILDER_MNEMONIC,
    }


def default_participant():
    return {
        "el_type": "geth",
        "el_image": "",
        "el_binary_path": "",
        "el_log_level": "",
        "el_storage_type": "",
        "el_extra_env_vars": {},
        "el_extra_labels": {},
        "el_extra_params": [],
        "el_extra_mounts": {},
        "el_devices": [],
        "el_tolerations": [],
        "el_volume_size": 0,
        "el_min_cpu": 0,
        "el_max_cpu": 0,
        "el_min_mem": 0,
        "el_max_mem": 0,
        "el_force_restart": False,
        "cl_type": "lighthouse",
        "cl_image": "",
        "cl_binary_path": "",
        "cl_log_level": "",
        "cl_extra_env_vars": {},
        "cl_extra_labels": {},
        "cl_extra_params": [],
        "cl_extra_mounts": {},
        "cl_devices": [],
        "cl_tolerations": [],
        "cl_volume_size": 0,
        "cl_min_cpu": 0,
        "cl_max_cpu": 0,
        "cl_min_mem": 0,
        "cl_max_mem": 0,
        "cl_force_restart": False,
        "supernode": False,
        "use_separate_vc": None,
        "vc_type": "",
        "vc_image": "",
        "vc_binary_path": "",
        "vc_log_level": "",
        "vc_extra_env_vars": {},
        "vc_extra_labels": {},
        "vc_extra_params": [],
        "vc_extra_mounts": {},
        "vc_devices": [],
        "vc_tolerations": [],
        "vc_min_cpu": 0,
        "vc_max_cpu": 0,
        "vc_min_mem": 0,
        "vc_max_mem": 0,
        "vc_force_restart": False,
        "use_remote_signer": None,
        "remote_signer_type": "web3signer",
        "remote_signer_image": "",
        "remote_signer_extra_env_vars": {},
        "remote_signer_extra_labels": {},
        "remote_signer_extra_params": [],
        "remote_signer_tolerations": [],
        "remote_signer_min_cpu": 0,
        "remote_signer_max_cpu": 0,
        "remote_signer_min_mem": 0,
        "remote_signer_max_mem": 0,
        "validator_count": None,
        "node_selectors": {},
        "tolerations": [],
        "count": 1,
        "snooper_enabled": None,
        "ethereum_metrics_exporter_enabled": None,
        "xatu_sentry_enabled": None,
        "prometheus_config": {
            "scrape_interval": "15s",
            "labels": None,
        },
        "blobber_enabled": False,
        "blobber_extra_params": [],
        "blobber_image": "ethpandaops/blobber:latest",
        "builder_network_params": None,
        "keymanager_enabled": None,
        "vc_beacon_node_indices": None,
        "checkpoint_sync_enabled": None,
        "skip_start": False,
        # fast_forward.runs: the name of the generated run this participant's nodes follow; empty for the first run.
        "ff_run": "",
        "ff_role": "main",
    }


def get_default_blockscout_params():
    return {
        "image": "ghcr.io/blockscout/blockscout:latest",
        "verif_image": "ghcr.io/blockscout/smart-contract-verifier:latest",
        "frontend_image": "ghcr.io/blockscout/frontend:latest",
        "env": {},
    }


def get_default_dora_params():
    return {
        "image": constants.DEFAULT_DORA_IMAGE,
        "env": {},
    }


def get_default_fast_forward_params():
    return {
        "enabled": False,
        "until": None,
        "history": "checkpoint",
        "image": "ghcr.io/ethpandaops/timeskip:latest",
        "el_image": "ghcr.io/paradigmxyz/reth:latest",
        # Generated runs for a deep-reorg test (EIP-8252): the first finalizes, the second forks from it at
        # split_epoch and runs for epochs, e.g. [{name: a}, {name: b, split_epoch: 6, epochs: 20}].
        "runs": None,
        # A disruptoor API next to the enclave, such as on rootless Docker; by default the package launches one.
        "disruptoor_url": None,
        # Storage-writing transactions in every generated block from the split on (or slot 1), sent by timeskip from
        # the genesis-funded accounts: {gas_per_block: 30000000, tx_gas: 10000000, senders: 8}.
        "load": None,
        # The assertoor playbook added to assertoor's tests for fast_forward.runs; the default needs assertoor's
        # fast-forward-deep-reorg playbook on master (ethpandaops/assertoor#254).
        "playbook": "https://raw.githubusercontent.com/ethpandaops/assertoor/master/playbooks/dev/fast-forward-deep-reorg.yaml",
    }


FAST_FORWARD_MIN_CHECKPOINT_EPOCH = 2

# How beacon nodes get the generated history: start from its last finalized checkpoint, or import every block.
FAST_FORWARD_HISTORIES = ("checkpoint", "full")
# The timeskip worker's checkpoint beacon API, at the root of its own port (Prysm drops any path prefix).
FAST_FORWARD_CHECKPOINT_SYNC_URL = "http://ff-worker:5052"

# The checkpoint path needs a finalized checkpoint after genesis, which first exists at the start of epoch 3.
FAST_FORWARD_MIN_CHECKPOINT_END_EPOCH = 3

# Epochs of history past the target epoch before the head state shows each target state.
FAST_FORWARD_STATES = {"activated": 0, "justified": 1, "finalized": 2}

# state: activating hands over this many slots before the until epoch, so it activates live.
FAST_FORWARD_ACTIVATING = "activating"
FAST_FORWARD_ACTIVATING_SLOTS_BEFORE = 10

# Time from genesis placement to the activating handover, covering generation, insertion and VC start.
FAST_FORWARD_ACTIVATING_LAUNCH_SECONDS = 90
# Must match HANDOVER_LEAD_SLOTS in src/fast_forward/fast_forward.star.
FAST_FORWARD_HANDOVER_LEAD_SLOTS = 4

# Scheduled forks the generator can build through; anything else has to activate live, after the cut-off.
FAST_FORWARD_GENERATED_FORKS = (
    "altair",
    "bellatrix",
    "capella",
    "deneb",
    "electra",
    "fulu",
    "gloas",
    "bpo_1",
    "bpo_2",
    "bpo_3",
    "bpo_4",
    "bpo_5",
)

FAST_FORWARD_SCHEDULE_KEYS = (
    ("altair", "altair_fork_epoch"),
    ("bellatrix", "bellatrix_fork_epoch"),
    ("capella", "capella_fork_epoch"),
    ("deneb", "deneb_fork_epoch"),
    ("electra", "electra_fork_epoch"),
    ("fulu", "fulu_fork_epoch"),
    ("gloas", "gloas_fork_epoch"),
    ("heze", "heze_fork_epoch"),
    ("bpo_1", "bpo_1_epoch"),
    ("bpo_2", "bpo_2_epoch"),
    ("bpo_3", "bpo_3_epoch"),
    ("bpo_4", "bpo_4_epoch"),
    ("bpo_5", "bpo_5_epoch"),
)


def fast_forward_disabled(fast_forward):
    return struct(
        enabled=False,
        state=None,
        target_epoch=None,
        target_slot=None,
        end_epoch=None,
        cutoff_epoch=None,
        cutoff_fork=None,
        genesis_slot=None,
        max_slot=None,
        handover_slot=None,
        slots_before=None,
        until_name=None,
        history=None,
        checkpoint_sync_url=None,
        image=fast_forward["image"],
        el_image=fast_forward["el_image"],
        busybox_image=fast_forward["busybox_image"],
        curl_image=fast_forward["curl_image"],
        disruptoor_url=None,
        playbook=None,
        tx_load=None,
        runs=None,
    )


# Resolve `until` into the target state and the generated-history end; later scheduled forks activate live.
# Helper images fast_forward runs besides timeskip and its builder EL.
FAST_FORWARD_BUSYBOX_IMAGE = "busybox:1.37.0-musl"
FAST_FORWARD_CURL_IMAGE = "badouralix/curl-jq"


def resolve_fast_forward(fast_forward, network_params, docker_cache_params):
    fast_forward["busybox_image"] = FAST_FORWARD_BUSYBOX_IMAGE
    fast_forward["curl_image"] = FAST_FORWARD_CURL_IMAGE
    for key in ("image", "el_image", "busybox_image", "curl_image"):
        fast_forward[key] = shared_utils.docker_cache_image_calc(
            docker_cache_params, fast_forward[key]
        )
    if not fast_forward["enabled"]:
        return fast_forward_disabled(fast_forward)
    if network_params["network"] != constants.NETWORK_NAME.kurtosis:
        fail("fast_forward only works on a fresh kurtosis network")
    if fast_forward["history"] not in FAST_FORWARD_HISTORIES:
        fail(
            "fast_forward.history must be one of {0}, got '{1}'".format(
                FAST_FORWARD_HISTORIES, fast_forward["history"]
            )
        )

    schedule = []
    epochs = {}
    for name, key in FAST_FORWARD_SCHEDULE_KEYS:
        epoch = network_params.get(key, constants.FAR_FUTURE_EPOCH)
        epochs[name] = epoch
        if epoch != constants.FAR_FUTURE_EPOCH:
            schedule.append((name, epoch))

    until = fast_forward["until"] if fast_forward["until"] != None else {}
    if type(until) != "dict":
        fail(
            "fast_forward.until must be a map, e.g. {{fork: gloas, state: finalized}} or {{epoch: 10, state: justified}}, got {0}".format(
                until
            )
        )
    for key in until:
        if key not in ("fork", "epoch", "state", "slots_before"):
            fail(
                "fast_forward.until: unknown key '{0}', expected fork, epoch, state or slots_before".format(
                    key
                )
            )
    if "fork" in until and "epoch" in until:
        fail("fast_forward.until: set fork or epoch, not both")
    if until and (
        "state" not in until or ("fork" not in until and "epoch" not in until)
    ):
        fail(
            "fast_forward.until needs fork or epoch, and state, e.g. {{fork: gloas, state: finalized}}, got {0}".format(
                until
            )
        )
    state = until.get("state", "finalized")
    if state not in FAST_FORWARD_STATES and state != FAST_FORWARD_ACTIVATING:
        fail(
            "fast_forward.until.state must be one of {0}, got '{1}'".format(
                [FAST_FORWARD_ACTIVATING] + list(FAST_FORWARD_STATES.keys()), state
            )
        )
    slots_before = until.get("slots_before", FAST_FORWARD_ACTIVATING_SLOTS_BEFORE)
    if "slots_before" in until:
        if state != FAST_FORWARD_ACTIVATING:
            fail("fast_forward.until.slots_before only applies to state: activating")
        if type(slots_before) != "int" or slots_before < 1:
            fail(
                "fast_forward.until.slots_before must be an integer of at least 1, got {0}".format(
                    slots_before
                )
            )

    until_fork = None
    if "epoch" in until:
        if type(until["epoch"]) != "int" or until["epoch"] < 0:
            fail(
                "fast_forward.until.epoch must be a non-negative integer, got {0}".format(
                    until["epoch"]
                )
            )
        until_epoch = until["epoch"]
    else:
        until_fork = until.get("fork")
        if until_fork == None:
            for name, epoch in schedule:
                if until_fork == None or epoch >= epochs[until_fork]:
                    until_fork = name
        if until_fork not in epochs:
            fail(
                "fast_forward.until.fork: unknown fork '{0}', expected one of {1}".format(
                    until_fork, [name for name, _ in FAST_FORWARD_SCHEDULE_KEYS]
                )
            )
        if epochs[until_fork] == constants.FAR_FUTURE_EPOCH:
            fail(
                "fast_forward.until.fork: {0} is not scheduled in network_params".format(
                    until_fork
                )
            )
        until_epoch = epochs[until_fork]

    slots_per_epoch = 8 if network_params["preset"] == "minimal" else 32
    until_name = until_fork if until_fork != None else "epoch {0}".format(until_epoch)
    if state == FAST_FORWARD_ACTIVATING:
        if fast_forward.get("runs") != None:
            fail("fast_forward.runs needs until.state: finalized")
        if fast_forward.get("load") != None:
            fail("fast_forward.load needs until.state: finalized or justified")
        return resolve_activating(
            fast_forward,
            network_params,
            schedule,
            until_name,
            until_epoch,
            slots_before,
            slots_per_epoch,
        )

    target_epoch = until_epoch
    if state != "activated":
        target_epoch = max(FAST_FORWARD_MIN_CHECKPOINT_EPOCH, until_epoch)
    end_epoch = target_epoch + FAST_FORWARD_STATES[state]
    target_slot = end_epoch * slots_per_epoch
    if target_slot == 0:
        return fast_forward_disabled(fast_forward)

    cutoff_epoch = None
    cutoff_fork = None
    for name, epoch in schedule:
        if epoch > end_epoch:
            if cutoff_epoch == None or epoch < cutoff_epoch:
                cutoff_epoch = epoch
                cutoff_fork = name
            continue
        if epoch > until_epoch:
            fail(
                "fast_forward: {0} activates at epoch {1}, before a chain generated until {2} is {3} at epoch {4} (generated history runs to the start of epoch {5}); use until.fork: {0}, or schedule {0} at epoch >= {6}".format(
                    name,
                    epoch,
                    until_name,
                    state,
                    target_epoch,
                    end_epoch,
                    end_epoch + 1,
                )
            )
        if name not in FAST_FORWARD_GENERATED_FORKS:
            fail(
                "fast_forward: timeskip cannot generate {0} yet (scheduled at epoch {1}, inside the generated history up to the start of epoch {2}); stop before it with until, or use a timeskip image that supports {0}".format(
                    name, epoch, end_epoch
                )
            )

    history = fast_forward["history"]
    if history == "checkpoint" and end_epoch < FAST_FORWARD_MIN_CHECKPOINT_END_EPOCH:
        history = "full"
    return struct(
        enabled=True,
        state=state,
        target_epoch=target_epoch,
        target_slot=target_slot,
        end_epoch=end_epoch,
        cutoff_epoch=cutoff_epoch,
        cutoff_fork=cutoff_fork,
        genesis_slot=target_slot,
        max_slot=cutoff_epoch * slots_per_epoch - 1 if cutoff_epoch != None else None,
        handover_slot=None,
        slots_before=None,
        until_name=until_name,
        history=history,
        checkpoint_sync_url=FAST_FORWARD_CHECKPOINT_SYNC_URL
        if history == "checkpoint"
        else None,
        image=fast_forward["image"],
        el_image=fast_forward["el_image"],
        busybox_image=fast_forward["busybox_image"],
        curl_image=fast_forward["curl_image"],
        disruptoor_url=fast_forward.get("disruptoor_url"),
        playbook=fast_forward["playbook"],
        tx_load=resolve_load(
            fast_forward.get("load"),
            # gas_limit 0 means the CL target is unset; the genesis limit then holds.
            network_params["genesis_gaslimit"]
            if network_params["gas_limit"] == 0
            else min(network_params["genesis_gaslimit"], network_params["gas_limit"]),
        ),
        runs=resolve_runs(
            fast_forward, state, history, target_epoch, end_epoch, slots_per_epoch
        ),
    )


# The largest transaction gas limit an EL accepts (EIP-7825).
FAST_FORWARD_MAX_TX_GAS = 16777216


def resolve_load(params, gas_limit):
    if params == None:
        return None
    if type(params) != "dict":
        fail("fast_forward.load must be a map, e.g. {gas_per_block: 30000000}")
    for key in params:
        if key not in ("gas_per_block", "tx_gas", "senders"):
            fail(
                "fast_forward.load: unknown key '{0}', expected gas_per_block, tx_gas or senders".format(
                    key
                )
            )
    gas_per_block = params.get("gas_per_block", 0)
    if type(gas_per_block) != "int" or gas_per_block <= 0:
        fail("fast_forward.load.gas_per_block must be a positive integer")
    # Above the EIP-1559 target the base fee rises every block for the whole run.
    if gas_per_block > gas_limit // 2:
        fail(
            "fast_forward.load.gas_per_block {0} is above half the gas limit ({1}); the base fee would rise every block".format(
                gas_per_block, gas_limit // 2
            )
        )
    tx_gas = params.get("tx_gas", 10000000)
    if type(tx_gas) != "int" or tx_gas <= 0 or tx_gas > FAST_FORWARD_MAX_TX_GAS:
        fail(
            "fast_forward.load.tx_gas must be a positive integer of at most {0}".format(
                FAST_FORWARD_MAX_TX_GAS
            )
        )
    senders = params.get("senders", 8)
    if type(senders) != "int" or senders <= 0:
        fail("fast_forward.load.senders must be a positive integer")
    return struct(
        gas_per_block=gas_per_block,
        tx_gas=tx_gas,
        senders=senders,
    )


# Two generated runs from a shared prefix: from split_epoch on, the validators of the first run's participants (the
# finalizing majority) build and attest only on it, and those of the second run's participants only on the second,
# which runs for epochs epochs. The second run's nodes import it isolated by a disruptoor cl_p2p partition, with their
# validator clients held back until their beacon node has followed the first run (see fast_forward.star).
def resolve_runs(
    fast_forward, state, history, target_epoch, end_epoch, slots_per_epoch
):
    runs = fast_forward.get("runs")
    if runs == None:
        return None
    if type(runs) != "list" or len(runs) != 2:
        fail(
            "fast_forward.runs must list two runs, e.g. [{name: a}, {name: b, split_epoch: 6, epochs: 20}]"
        )
    names = []
    for index, run in enumerate(runs):
        if type(run) != "dict":
            fail("fast_forward.runs[{0}] must be a map".format(index))
        allowed = ("name",) if index == 0 else ("name", "split_epoch", "epochs")
        for key in run:
            if key not in allowed:
                fail(
                    "fast_forward.runs[{0}]: unknown key '{1}', expected one of {2}".format(
                        index, key, allowed
                    )
                )
        name = run.get("name", "")
        if type(name) != "string" or name == "" or name in names:
            fail("fast_forward.runs[{0}] needs a unique name".format(index))
        for char in name.elems():
            if not (char.isalnum() or char == "-"):
                fail(
                    "fast_forward.runs[{0}].name may only hold letters, digits and '-'".format(
                        index
                    )
                )
        names.append(name)
    fork = runs[1]
    split_epoch = fork.get("split_epoch", 6)
    epochs = fork.get("epochs", 20)
    if history != "full" or state != "finalized":
        fail("fast_forward.runs needs history: full and until.state: finalized")
    if type(split_epoch) != "int" or split_epoch < 4:
        fail("fast_forward.runs[1].split_epoch must be an integer of at least 4")
    if type(epochs) != "int" or epochs < 1:
        fail("fast_forward.runs[1].epochs must be a positive integer")
    if split_epoch + epochs > end_epoch or target_epoch < split_epoch + 2:
        fail(
            "fast_forward.runs: {0} runs to epoch {1}, so until.epoch must be at least {2}: it ends inside the generated history and {3} finalizes past the split".format(
                names[1],
                split_epoch + epochs,
                max(split_epoch + 2, split_epoch + epochs - 2),
                names[0],
            )
        )
    return struct(
        main=names[0],
        fork=names[1],
        split_epoch=split_epoch,
        split_slot=split_epoch * slots_per_epoch,
        fork_last_slot=(split_epoch + epochs) * slots_per_epoch - 1,
    )


# Validators take over slots_before slots ahead of the until epoch, which then activates live; genesis is placed
# so the launch finishes before that handover.
def resolve_activating(
    fast_forward,
    network_params,
    schedule,
    until_name,
    until_epoch,
    slots_before,
    slots_per_epoch,
):
    if until_epoch == 0:
        fail(
            "fast_forward: {0} activates at genesis, so there is nothing to generate before it; schedule it later or use state: activated".format(
                until_name
            )
        )
    seconds_per_slot = network_params["seconds_per_slot"]
    # The launch budget, plus the handover lead replay-beacon keeps before a fixed handover slot and one more slot.
    launch_slots = (
        (FAST_FORWARD_ACTIVATING_LAUNCH_SECONDS + seconds_per_slot - 1)
        // seconds_per_slot
        + FAST_FORWARD_HANDOVER_LEAD_SLOTS
        + 1
    )
    handover_slot = until_epoch * slots_per_epoch - slots_before - 1
    genesis_slot = handover_slot - launch_slots
    if genesis_slot < 1:
        min_epoch = (
            slots_before + launch_slots + 2 + slots_per_epoch - 1
        ) // slots_per_epoch
        fail(
            "fast_forward: {0} at epoch {1} is too early to start {2} slots before it; schedule it at epoch {3} or later, or turn fast_forward off".format(
                until_name, until_epoch, slots_before, min_epoch
            )
        )

    cutoff_epoch = None
    cutoff_fork = None
    for name, epoch in schedule:
        if epoch * slots_per_epoch > handover_slot:
            if cutoff_epoch == None or epoch < cutoff_epoch:
                cutoff_epoch = epoch
                cutoff_fork = name
        elif name not in FAST_FORWARD_GENERATED_FORKS:
            fail(
                "fast_forward: timeskip cannot generate {0} yet (scheduled at epoch {1}, before the handover at slot {2}); stop before it with until, or use a timeskip image that supports {0}".format(
                    name, epoch, handover_slot + 1
                )
            )

    history = fast_forward["history"]
    if (
        history == "checkpoint"
        and genesis_slot // slots_per_epoch < FAST_FORWARD_MIN_CHECKPOINT_END_EPOCH
    ):
        history = "full"
    return struct(
        enabled=True,
        state=FAST_FORWARD_ACTIVATING,
        target_epoch=until_epoch,
        target_slot=handover_slot,
        end_epoch=handover_slot // slots_per_epoch,
        cutoff_epoch=cutoff_epoch,
        cutoff_fork=cutoff_fork,
        genesis_slot=genesis_slot,
        max_slot=handover_slot,
        handover_slot=handover_slot,
        slots_before=slots_before,
        until_name=until_name,
        history=history,
        checkpoint_sync_url=FAST_FORWARD_CHECKPOINT_SYNC_URL
        if history == "checkpoint"
        else None,
        image=fast_forward["image"],
        el_image=fast_forward["el_image"],
        busybox_image=fast_forward["busybox_image"],
        curl_image=fast_forward["curl_image"],
        disruptoor_url=None,
        playbook=None,
        tx_load=None,
        runs=None,
    )


# Flags that keep a B execution client peerless: with these and the launchers' own discv4 flags its discovery is off,
# and it has no boot nodes, so nothing dials it and it dials no one. Peer limits stay at their defaults, so the
# deep-reorg playbook can give it devp2p peers with admin_addPeer once its local reorg is done; until then it can only
# follow its beacon node.
FF_B_EL_ISOLATION = {
    constants.EL_TYPE.geth: ["--discovery.v5=false"],
    constants.EL_TYPE.ethrex: ["--p2p.discv5=false"],
    constants.EL_TYPE.reth: ["--disable-discv5-discovery"],
    constants.EL_TYPE.besu: ["--discovery-enabled=false"],
    constants.EL_TYPE.erigon: ["--discovery.v5=false"],
    constants.EL_TYPE.nethermind: ["--Init.DiscoveryEnabled=false"],
}

# Per-client defaults for the second run's beacon nodes, separate from their isolation (a disruptoor partition):
# finalized range sync must send every payload to the EL, and reconstructing a deep reorg can take longer than the
# default Engine API timeout.
FF_B_CL_FLAGS = {
    constants.CL_TYPE.lighthouse: [
        "--disable-optimistic-finalized-sync",
        "--execution-timeout-multiplier=10",
    ],
}


FF_RUN_LABEL = "ethereum-package.ff-run"


# Labels every participant's services with its run, and keeps the second run's ELs peerless.
def apply_ff_run_defaults(participant, index, fast_forward):
    runs = fast_forward.runs if fast_forward.enabled else None
    run = participant["ff_run"]
    if runs == None:
        if run != "":
            fail("ff_run needs fast_forward.runs")
        participant["ff_role"] = "main"
        return
    if run == "":
        run = runs.main
    if run not in (runs.main, runs.fork):
        fail(
            "ff_run must name a fast_forward run ({0} or {1}), got '{2}'".format(
                runs.main, runs.fork, run
            )
        )
    participant["ff_run"] = run
    participant["ff_role"] = "main" if run == runs.main else "fork"
    for key in ("el_extra_labels", "cl_extra_labels", "vc_extra_labels"):
        participant[key] = participant[key] | {FF_RUN_LABEL: run}
    if run == runs.main:
        return
    if index == 0:
        fail(
            "the first participant is everyone's boot node, so it must be on the first run"
        )
    if participant["el_type"] not in FF_B_EL_ISOLATION:
        fail(
            "ff_run {0} has no peerless flags for {1}".format(
                run, participant["el_type"]
            )
        )
    participant["snooper_enabled"] = True
    for key, flags in (
        ("el_extra_params", FF_B_EL_ISOLATION[participant["el_type"]]),
        ("cl_extra_params", FF_B_CL_FLAGS.get(participant["cl_type"], [])),
    ):
        # A flag the participant already sets, with any value, wins over the default.
        names = [param.split("=", 1)[0] for param in participant[key]]
        for flag in flags:
            if flag.split("=", 1)[0] not in names:
                participant[key] = participant[key] + [flag]


# Fast-forward keeps keys out of beacon nodes until handover (separate VCs), plus API-import flags.
def apply_fast_forward_participant_defaults(participant):
    cl_type = participant["cl_type"]
    # Grandine has no separate validator client yet, so its keys would be in the beacon node from the start.
    if cl_type == constants.CL_TYPE.grandine:
        fail(
            "fast_forward does not support Grandine yet: it needs a separate validator client, which Grandine does not have"
        )
    participant["use_separate_vc"] = True
    extra = {
        "el_extra_params": {constants.EL_TYPE.geth: ["--syncmode=full"]},
        "cl_extra_params": {
            constants.CL_TYPE.teku: ["--Xstartup-target-peer-count=0"],
            constants.CL_TYPE.lodestar: ["--network.allowPublishToZeroPeers"],
        },
    }
    for key, by_type in extra.items():
        client = participant["el_type"] if key == "el_extra_params" else cl_type
        for flag in by_type.get(client, []):
            if flag not in participant[key]:
                participant[key] = participant[key] + [flag]
    vc_type = participant["vc_type"] if participant["vc_type"] != "" else cl_type
    if vc_type == constants.VC_TYPE.nimbus:
        flag = "--doppelganger-detection=false"
        if flag not in participant["vc_extra_params"]:
            participant["vc_extra_params"] = participant["vc_extra_params"] + [flag]


def get_default_trueblocks_params():
    return {
        "image": constants.DEFAULT_TRUEBLOCKS_IMAGE,
        "config_version": "v5.0.0",
        "target_rpc_url": "",
        "target_index": 0,
        # 0 means "use the network-aware default". These end up in the rendered
        # trueBlocks.toml and govern any future `chifra scrape` invocations
        # (e.g. via the POST /scrape API).
        "scrape": {
            "apps_per_chunk": 0,
            "snap_to_grid": 0,
            "first_snap": 0,
            "unripe_dist": 0,
        },
        "env": {},
    }


def get_default_checkpointz_params():
    return {
        "image": constants.DEFAULT_CHECKPOINTZ_IMAGE,
    }


def get_default_docker_cache_params():
    return {
        "enabled": False,
        "url": "",
        "dockerhub_prefix": "/dh/",
        "github_prefix": "/gh/",
        "google_prefix": "/gcr/",
    }


def get_default_mev_params(mev_type, preset):
    mev_relay_image = constants.DEFAULT_FLASHBOTS_RELAY_IMAGE
    mev_builder_image = constants.DEFAULT_FLASHBOTS_BUILDER_IMAGE
    if preset == "minimal":
        mev_builder_cl_image = DEFAULT_CL_IMAGES_MINIMAL[constants.CL_TYPE.lighthouse]
    else:
        mev_builder_cl_image = DEFAULT_CL_IMAGES[constants.CL_TYPE.lighthouse]
    mev_builder_extra_data = None
    mev_builder_subsidy = 0
    mev_boost_image = constants.DEFAULT_FLASHBOTS_MEV_BOOST_IMAGE
    mev_boost_args = ["mev-boost", "--relay-check"]
    mev_relay_api_extra_args = []
    mev_relay_api_extra_env_vars = {}
    mev_relay_housekeeper_extra_args = []
    mev_relay_housekeeper_extra_env_vars = {}
    mev_relay_website_extra_args = []
    mev_relay_website_extra_env_vars = {}
    mev_builder_extra_args = []
    mev_builder_cl_extra_params = []
    launch_adminer = False
    mev_builder_prometheus_config = {
        "scrape_interval": "15s",
        "labels": None,
        "storage_tsdb_retention_time": "1d",
        "storage_tsdb_retention_size": "512MB",
        "min_cpu": 10,
        "max_cpu": 1000,
        "min_mem": 128,
        "max_mem": 2048,
    }

    if mev_type == constants.MEV_RS_MEV_TYPE:
        if preset == "minimal":
            mev_relay_image = constants.DEFAULT_MEV_RS_IMAGE_MINIMAL
            mev_builder_image = constants.DEFAULT_MEV_RS_IMAGE_MINIMAL
            mev_builder_cl_image = DEFAULT_CL_IMAGES_MINIMAL[
                constants.CL_TYPE.lighthouse
            ]
            mev_boost_image = constants.DEFAULT_MEV_RS_IMAGE_MINIMAL
        else:
            mev_relay_image = constants.DEFAULT_MEV_RS_IMAGE
            mev_builder_image = constants.DEFAULT_MEV_RS_IMAGE
            mev_builder_cl_image = DEFAULT_CL_IMAGES[constants.CL_TYPE.lighthouse]
            mev_boost_image = constants.DEFAULT_MEV_RS_IMAGE
        mev_builder_extra_data = "0x68656C6C6F20776F726C640A"  # "hello world\n"
        mev_builder_extra_args = ["--mev-builder-config=" + "/config/config.toml"]

    if mev_type == constants.COMMIT_BOOST_MEV_TYPE:
        mev_relay_image = constants.DEFAULT_FLASHBOTS_RELAY_IMAGE
        mev_builder_image = constants.DEFAULT_FLASHBOTS_BUILDER_IMAGE
        mev_boost_image = constants.DEFAULT_COMMIT_BOOST_MEV_BOOST_IMAGE
        mev_builder_cl_image = DEFAULT_CL_IMAGES[constants.CL_TYPE.lighthouse]
        mev_builder_extra_data = (
            "0x436F6D6D69742D426F6F737420F09F93BB"  # Commit-Boost 📻
        )

    if mev_type == constants.MOCK_MEV_TYPE:
        mev_builder_image = constants.DEFAULT_MOCK_MEV_IMAGE
        mev_boost_image = constants.DEFAULT_FLASHBOTS_MEV_BOOST_IMAGE

    if mev_type == constants.HELIX_MEV_TYPE:
        mev_relay_image = constants.DEFAULT_HELIX_RELAY_IMAGE
        mev_builder_image = constants.DEFAULT_FLASHBOTS_BUILDER_IMAGE
        mev_boost_image = constants.DEFAULT_FLASHBOTS_MEV_BOOST_IMAGE
        mev_builder_cl_image = DEFAULT_CL_IMAGES[constants.CL_TYPE.lighthouse]
        mev_builder_extra_data = "0x48656C6978"  # "Helix" in hex

    return {
        "mev_relay_image": mev_relay_image,
        "mev_builder_image": mev_builder_image,
        "mock_mev_image": (
            mev_builder_image if mev_type == constants.MOCK_MEV_TYPE else None
        ),
        "mev_builder_subsidy": mev_builder_subsidy,
        "mev_builder_cl_image": mev_builder_cl_image,
        "mev_builder_extra_data": mev_builder_extra_data,
        "mev_builder_extra_args": mev_builder_extra_args,
        "mev_builder_cl_extra_params": mev_builder_cl_extra_params,
        "mev_boost_image": mev_boost_image,
        "mev_boost_args": mev_boost_args,
        "mev_relay_api_extra_args": mev_relay_api_extra_args,
        "mev_relay_api_extra_env_vars": mev_relay_api_extra_env_vars,
        "mev_relay_housekeeper_extra_args": mev_relay_housekeeper_extra_args,
        "mev_relay_housekeeper_extra_env_vars": mev_relay_housekeeper_extra_env_vars,
        "mev_relay_website_extra_args": mev_relay_website_extra_args,
        "mev_relay_website_extra_env_vars": mev_relay_website_extra_env_vars,
        "mev_builder_prometheus_config": mev_builder_prometheus_config,
        "launch_adminer": launch_adminer,
        "run_multiple_relays": False,
        "helix_relay_image": constants.DEFAULT_HELIX_RELAY_IMAGE,
        "commit_boost_config": "",
    }


def get_default_tx_fuzz_params():
    return {
        "image": "ethpandaops/tx-fuzz:master",
        "tx_fuzz_extra_args": [],
    }


def get_default_rakoon_params():
    return {
        "image": "ethpandaops/fuzztools:main",
        "tx_type": "eip7702",
        "workers": 50,
        "batch_size": 100,
        "seed": "",
        "fuzzing": True,
        "poll_interval": "",
        "extra_args": [],
    }


def get_default_assertoor_params():
    return {
        "image": constants.DEFAULT_ASSERTOOR_IMAGE,
        "run_stability_check": False,
        "run_block_proposal_check": False,
        "run_lifecycle_test": False,
        "run_transaction_test": False,
        "run_blob_transaction_test": False,
        "run_opcodes_transaction_test": False,
        "tests": [],
    }


def get_default_prometheus_params():
    return {
        "storage_tsdb_retention_time": "1d",
        "storage_tsdb_retention_size": "512MB",
        "min_cpu": 10,
        "max_cpu": 1000,
        "min_mem": 128,
        "max_mem": 2048,
        "image": "prom/prometheus:v3.2.1",
    }


def get_default_grafana_params():
    return {
        "additional_dashboards": [],
        "min_cpu": 10,
        "max_cpu": 1000,
        "min_mem": 128,
        "max_mem": 2048,
        "image": "grafana/grafana:latest",
    }


def get_default_tempo_params():
    return {
        "min_cpu": 10,
        "max_cpu": 1000,
        "min_mem": 128,
        "max_mem": 2048,
        "image": "grafana/tempo:latest",
    }


def get_default_xatu_params():
    return {
        "image": "ethpandaops/xatu:latest",
        "clickhouse_image": "clickhouse/clickhouse-server:26.3",
        "cannon_enabled": True,
        "cannon_el_enabled": True,
        "cannon_el_image": "ethpandaops/xatu:cryo-latest",
        "mimicry_enabled": True,
        "discovery_enabled": True,
        "relay_monitor_enabled": True,
    }


def get_default_xatu_sentry_params():
    return {
        "xatu_sentry_image": "ethpandaops/xatu:latest",
        "xatu_server_addr": "localhost:8080",
        "xatu_server_headers": {},
        "xatu_server_tls": False,
        "beacon_subscriptions": [
            "attestation",
            "single_attestation",
            "block",
            "block_gossip",
            "chain_reorg",
            "finalized_checkpoint",
            "head",
            "voluntary_exit",
            "contribution_and_proof",
            "blob_sidecar",
            "data_column_sidecar",
        ],
    }


def get_default_snooper_params():
    return {
        "enabled": False,
        "image": constants.DEFAULT_SNOOPER_IMAGE,
        "extra_args": [],
        "extra_env_vars": {},
    }


def get_default_spamoor_params():
    return {
        "image": constants.DEFAULT_SPAMOOR_IMAGE,
        "min_cpu": 100,
        "max_cpu": 2000,
        "min_mem": 100,
        "max_mem": 800,
        "extra_args": [],
        # start spamoor's built-in "Regular Chain Load" default group on first launch
        "start_chainload": True,
        # start spamoor's built-in "Fuzzing" default group on first launch
        "start_fuzzing": False,
        # additional built-in defaults (by technical key) to start on first launch
        "defaults": [],
        "spammers": [
            # default spammers
            {
                "name": "EOA Spammer (Kurtosis Package)",
                "description": "200 type-2 eoa transactions per slot, gas limit 20 gwei",
                "scenario": "eoatx",
                "config": {
                    "throughput": 200,
                    "max_pending": 400,
                    "max_wallets": 200,
                    "base_fee": 20,
                },
            },
            {
                "name": "Blob Spammer (Kurtosis Package)",
                "description": "3 type-4 blob transactions per slot with 1-2 sidecars each, gas/blobgas limit 20 gwei",
                "scenario": "blob-combined",
                "config": {
                    "throughput": 6,
                    "sidecars": 2,
                    "max_pending": 6,
                    "max_wallets": 20,
                    "base_fee": 20,
                    "blob_fee": 20,
                },
            },
        ],
    }


def get_default_disruptoor_params():
    return {
        "image": constants.DEFAULT_DISRUPTOOR_IMAGE,
        "min_cpu": 100,
        "max_cpu": 1000,
        "min_mem": 128,
        "max_mem": 512,
        "log_level": "info",
        "log_format": "json",
        "config": {},
        "partitions": [],
        "shaping": [],
        "extra_args": [],
    }


def get_default_slashoor_params():
    return {
        "image": constants.DEFAULT_SLASHOOR_IMAGE,
        "min_cpu": 100,
        "max_cpu": 1000,
        "min_mem": 128,
        "max_mem": 512,
        "extra_args": [],
        "log_level": "info",
        "beacon_timeout": "30s",
        "max_epochs_to_keep": 54000,
        "detector_enabled": True,
        "proposer_enabled": True,
        "submitter_enabled": True,
        "submitter_dry_run": False,
        "dora_enabled": True,
        "dora_url": "",
        "dora_scan_on_startup": True,
        "backfill_slots": 64,
    }


def get_default_mempool_bridge_params():
    return {
        "image": "ethpandaops/mempool-bridge:latest",
        "source_enodes": [],
        "mode": "p2p",
        "log_level": "",
        "send_concurrency": 10,
        "polling_interval": "10s",
        "retry_interval": "30s",
    }


def get_default_bootnodoor_params():
    return {
        "image": constants.DEFAULT_BOOTNODOOR_IMAGE,
        "min_cpu": 100,
        "max_cpu": 1000,
        "min_mem": 128,
        "max_mem": 512,
        "separate_keys": False,
        "extra_args": [],
    }


def get_default_zkboost_params():
    return {
        "image": constants.DEFAULT_ZKBOOST_IMAGE,
        "instances": [{"name": "zkboost"}],
        "zkvms": [],
        "env": {},
    }


def get_default_buildoor_params():
    return {
        "image": constants.DEFAULT_BUILDOOR_IMAGE,
        "extra_args": [],
        "builder_api": True,
        "epbs_builder": True,
        # Enable buildoor's builder lifecycle (it deposits/onboards its own
        # builder after genesis and tops it up), so builders work even when gloas
        # is not at genesis. Requires the EL RPC + wallet key, both already wired.
        "lifecycle": True,
        # List of {participant: <1-based index>, count: <n>} entries. Each entry
        # spins up `count` dedicated buildoor builder instances wired to that
        # participant's CL/EL. Builders are independent of the participants - a
        # builder reads one CL's payload_attributes stream and (in ePBS) gossips
        # bids to the whole network. Empty => no per-participant buildoors.
        "instances": [],
    }


def get_port_publisher_params(parameter_type, input_args=None):
    port_publisher_parameters = {
        "nat_exit_ip": "KURTOSIS_IP_ADDR_PLACEHOLDER",
        "el": {
            "enabled": False,
            "public_port_start": 32000,
            "nat_exit_ip": "KURTOSIS_IP_ADDR_PLACEHOLDER",
        },
        "cl": {
            "enabled": False,
            "public_port_start": 33000,
            "nat_exit_ip": "KURTOSIS_IP_ADDR_PLACEHOLDER",
        },
        "vc": {
            "enabled": False,
            "public_port_start": 34000,
            "nat_exit_ip": "KURTOSIS_IP_ADDR_PLACEHOLDER",
        },
        "remote_signer": {
            "enabled": False,
            "public_port_start": 35000,
            "nat_exit_ip": "KURTOSIS_IP_ADDR_PLACEHOLDER",
        },
        "additional_services": {
            "enabled": False,
            "public_port_start": 36000,
            "nat_exit_ip": "KURTOSIS_IP_ADDR_PLACEHOLDER",
        },
        "mev": {
            "enabled": False,
            "public_port_start": 37000,
            "nat_exit_ip": "KURTOSIS_IP_ADDR_PLACEHOLDER",
        },
        "other": {
            "enabled": False,
            "public_port_start": 38000,
            "nat_exit_ip": "KURTOSIS_IP_ADDR_PLACEHOLDER",
        },
    }
    if parameter_type == "default":
        return port_publisher_parameters
    else:
        for setting in input_args["port_publisher"]:
            if setting == "nat_exit_ip":
                # Handle global nat_exit_ip setting
                nat_exit_ip_value = input_args["port_publisher"][setting]
                port_publisher_parameters[setting] = nat_exit_ip_value
            else:
                # Handle service group settings
                for sub_setting in input_args["port_publisher"][setting]:
                    sub_setting_value = input_args["port_publisher"][setting][
                        sub_setting
                    ]
                    port_publisher_parameters[setting][sub_setting] = sub_setting_value
        return port_publisher_parameters


def enrich_disable_peer_scoring(parsed_arguments_dict):
    for index, participant in enumerate(parsed_arguments_dict["participants"]):
        if participant["cl_type"] == "lighthouse":
            participant["cl_extra_params"].append("--disable-peer-scoring")
        if participant["cl_type"] == "prysm":
            participant["cl_extra_params"].append("--disable-peer-scorer")
        if participant["cl_type"] == "teku":
            participant["cl_extra_params"].append("--Xp2p-gossip-scoring-enabled")
        if participant["cl_type"] == "lodestar":
            participant["cl_extra_params"].append("--disablePeerScoring")
        if participant["cl_type"] == "grandine":
            participant["cl_extra_params"].append("--disable-peer-scoring")
    return parsed_arguments_dict


# Wire the CL (and VC) of a single participant to an external builder/relay at
# mev_url. Shared by the global mev_type flow and the per-participant buildoor
# flow so both stay in sync as new clients are added.
def apply_external_builder_flags(participant, mev_url, gas_limit):
    if participant["cl_type"] == "lighthouse":
        participant["cl_extra_params"].append("--builder={0}".format(mev_url))
    if participant["vc_type"] == "lighthouse":
        if (
            gas_limit == 0
        ):  # if the gas limit is set we already enable builder-proposals
            participant["vc_extra_params"].append("--builder-proposals")
    if participant["cl_type"] == "lodestar":
        participant["cl_extra_params"].append("--builder")
        participant["cl_extra_params"].append("--builder.urls={0}".format(mev_url))
    if participant["vc_type"] == "lodestar":
        participant["vc_extra_params"].append("--builder")
    if participant["cl_type"] == "nimbus":
        participant["cl_extra_params"].append("--payload-builder=true")
        participant["cl_extra_params"].append(
            "--payload-builder-url={0}".format(mev_url)
        )
    if participant["vc_type"] == "nimbus":
        participant["vc_extra_params"].append("--payload-builder=true")
    if participant["cl_type"] == "teku":
        participant["cl_extra_params"].append("--builder-endpoint={0}".format(mev_url))
        participant["cl_extra_params"].append(
            "--validators-builder-registration-default-enabled=true"
        )
    if participant["vc_type"] == "teku":
        participant["vc_extra_params"].append(
            "--validators-builder-registration-default-enabled=true"
        )
    if participant["cl_type"] == "prysm":
        participant["cl_extra_params"].append("--http-mev-relay={0}".format(mev_url))
    if participant["vc_type"] == "prysm":
        participant["vc_extra_params"].append("--enable-builder")
    if participant["cl_type"] == "grandine":
        participant["cl_extra_params"].append("--builder-url={0}".format(mev_url))
    if participant["vc_type"] == "vero":
        participant["vc_extra_params"].append("--use-external-builder")
    if participant["cl_type"] == "ethlambda":
        participant["cl_extra_params"].append("--builder={0}".format(mev_url))
    if participant["vc_type"] == "ethlambda":
        participant["vc_extra_params"].append("--builder-proposals")


# buildoor builds a payload from the CL's payload_attributes SSE stream, so the
# CL feeding a buildoor instance must emit them on every slot.
def apply_buildoor_payload_attributes_flags(participant):
    if participant["cl_type"] == "lodestar":
        participant["cl_extra_params"].append("--emitPayloadAttributes=true")
    elif participant["cl_type"] == "prysm":
        participant["cl_extra_params"].append("--prepare-all-payloads")
    elif participant["cl_type"] == "lighthouse":
        participant["cl_extra_params"].append("--always-prepare-payload")
    elif participant["cl_type"] == "grandine":
        participant["cl_extra_params"].append(
            "--features=AlwaysPrepareExecutionPayload"
        )
    elif participant["cl_type"] == "consensoor":
        participant["cl_extra_params"].append("--emit-payload-attributes")
    elif participant["cl_type"] == "teku":
        participant["cl_extra_params"].append(
            "--Xfork-choice-updated-always-send-payload-attributes=true"
        )
    elif participant["cl_type"] == "nimbus":
        # nimbus does not require flags to emit payload_attributes.
        pass
    elif participant["cl_type"] == "ethlambda":
        participant["cl_extra_params"].append("--always-prepare-payload")


# Per-participant buildoor: each buildoor_params.instances entry spins up
# `count` dedicated buildoor services wired to the named participant's CL/EL.
# Builders are configured independently of the participants (a builder reads one
# CL's payload_attributes stream and, in ePBS, gossips bids to the whole
# network). This is independent of the global mev_type buildoor flow (a single
# shared buildoor for the whole network).
def enrich_buildoor_per_participant(parsed_arguments_dict):
    participants = parsed_arguments_dict["participants"]
    gas_limit = parsed_arguments_dict["network_params"]["gas_limit"]
    num_participants = len(participants)
    for instance in parsed_arguments_dict["buildoor_params"]["instances"]:
        index = instance["participant"] - 1
        count = instance.get("count", 1)
        participant = participants[index]
        index_str = shared_utils.zfill_custom(index + 1, len(str(num_participants)))
        # The CL has a single external-builder endpoint, so it is wired to the
        # participant's first buildoor instance. Any additional instances still
        # spin up (e.g. competing ePBS builders) but are not the CL's builder.
        service_name = shared_utils.get_buildoor_service_name(
            constants.BUILDOOR_SERVICE_NAME,
            participant["cl_type"],
            participant["el_type"],
            index_str,
            0,
            count,
        )
        mev_url = "http://{0}:{1}".format(
            service_name,
            constants.BUILDOOR_API_PORT,
        )
        apply_external_builder_flags(participant, mev_url, gas_limit)
        apply_buildoor_payload_attributes_flags(participant)
    return parsed_arguments_dict


# TODO perhaps clean this up into a map
def enrich_mev_extra_params(parsed_arguments_dict, mev_prefix, mev_port, mev_type):
    for index, participant in enumerate(parsed_arguments_dict["participants"]):
        index_str = shared_utils.zfill_custom(
            index + 1, len(str(len(parsed_arguments_dict["participants"])))
        )

        if mev_type == constants.COMMIT_BOOST_MEV_TYPE:
            prefix = constants.COMMIT_BOOST_SERVICE_NAME_PREFIX
        else:
            prefix = constants.MEV_BOOST_SERVICE_NAME_PREFIX

        if mev_type == constants.BUILDOOR_MEV_TYPE:
            # buildoor is a single shared builder service that the CLs contact
            # directly (no per-participant mev-boost sidecar). This is required for
            # the Gloas builder API (execution_payload_bid / builder_preferences /
            # beacon_block), which mev-boost does not proxy.
            mev_url = "http://{0}:{1}".format(
                constants.BUILDOOR_SERVICE_NAME,
                constants.BUILDOOR_API_PORT,
            )
        else:
            mev_url = "http://{0}-{1}-{2}-{3}:{4}".format(
                prefix,
                index_str,
                participant["cl_type"],
                participant["el_type"],
                mev_port,
            )

        apply_external_builder_flags(
            participant,
            mev_url,
            parsed_arguments_dict["network_params"]["gas_limit"],
        )

        # buildoor builds against the first participant's payload_attributes
        # SSE stream, so that CL must emit them on every slot.
        if mev_type == constants.BUILDOOR_MEV_TYPE and index == 0:
            apply_buildoor_payload_attributes_flags(participant)

    num_participants = len(parsed_arguments_dict["participants"])
    index_str = shared_utils.zfill_custom(
        num_participants + 1, len(str(num_participants + 1))
    )
    if (
        mev_type == constants.FLASHBOTS_MEV_TYPE
        or mev_type == constants.COMMIT_BOOST_MEV_TYPE
        or mev_type == constants.HELIX_MEV_TYPE
    ):
        mev_participant = default_participant()
        mev_participant["el_type"] = "reth-builder"
        mev_participant.update(
            {
                "el_image": parsed_arguments_dict["mev_params"]["mev_builder_image"],
                "cl_image": parsed_arguments_dict["mev_params"]["mev_builder_cl_image"],
                "cl_log_level": parsed_arguments_dict["global_log_level"],
                "cl_extra_params": [
                    "--always-prepare-payload",
                    "--prepare-payload-lookahead",
                    "8000",
                    "--disable-peer-scoring",
                    "--supernode",
                ]
                + parsed_arguments_dict["mev_params"]["mev_builder_cl_extra_params"],
                "el_extra_params": parsed_arguments_dict["mev_params"][
                    "mev_builder_extra_args"
                ],
                "validator_count": 0,
                "prometheus_config": parsed_arguments_dict["mev_params"][
                    "mev_builder_prometheus_config"
                ],
            }
        )

        parsed_arguments_dict["participants"].append(mev_participant)

    if mev_type == constants.MEV_RS_MEV_TYPE:
        mev_participant = default_participant()
        mev_participant["el_type"] = "reth-builder"
        mev_participant.update(
            {
                "el_image": parsed_arguments_dict["mev_params"]["mev_builder_image"],
                "cl_image": parsed_arguments_dict["mev_params"]["mev_builder_cl_image"],
                "cl_log_level": parsed_arguments_dict["global_log_level"],
                "cl_extra_params": [
                    "--always-prepare-payload",
                    "--prepare-payload-lookahead",
                    "8000",
                    "--disable-peer-scoring",
                ]
                + parsed_arguments_dict["mev_params"]["mev_builder_cl_extra_params"],
                "el_extra_params": parsed_arguments_dict["mev_params"][
                    "mev_builder_extra_args"
                ],
                "validator_count": 0,
            }
        )
        parsed_arguments_dict["participants"].append(mev_participant)
    if mev_type == constants.MOCK_MEV_TYPE:
        parsed_arguments_dict["mev_params"]["mock_mev_image"] = parsed_arguments_dict[
            "mev_params"
        ]["mock_mev_image"]
    return parsed_arguments_dict


def deep_copy_participant(participant):
    part = {}
    for k, v in participant.items():
        if type(v) == type([]):
            part[k] = list(v)
        else:
            part[k] = v
    return part


def get_public_ip(plan, global_tolerations=[], global_node_selectors={}):
    response = plan.run_sh(
        name="get-public-ip",
        description="Get the public IP address of the current machine",
        run="curl -s https://ident.me",
        tolerations=shared_utils.get_tolerations(global_tolerations=global_tolerations),
        node_selectors=global_node_selectors,
    )
    return response.output


def docker_cache_image_override(plan, result):
    plan.print("Docker cache is enabled, overriding image urls")
    participant_overridable_image = [
        "el_image",
        "cl_image",
        "vc_image",
        "remote_signer_image",
        "blobber_image",
    ]
    tooling_overridable_image = [
        "dora_params.image",
        "assertoor_params.image",
        "mev_params.mev_relay_image",
        "mev_params.mev_builder_image",
        "mev_params.mev_builder_cl_image",
        "mev_params.mev_boost_image",
        "mev_params.mock_mev_image",
        "xatu_sentry_params.xatu_sentry_image",
        "xatu_params.image",
        "xatu_params.clickhouse_image",
        "xatu_params.cannon_el_image",
        "tx_fuzz_params.image",
        "rakoon_params.image",
        "prometheus_params.image",
        "grafana_params.image",
        "tempo_params.image",
        "spamoor_params.image",
        "disruptoor_params.image",
        "ethereum_genesis_generator_params.image",
        "trueblocks_params.image",
    ]

    if result["docker_cache_params"]["url"] == "":
        fail(
            "docker_cache_params.url is empty or spaces, please provide a valid docker cache url, or disable the docker cache"
        )
    for index, participant in enumerate(result["participants"]):
        for images in participant_overridable_image:
            if result["docker_cache_params"]["url"] in participant[images]:
                break
            elif constants.CONTAINER_REGISTRY.ghcr in participant[images]:
                participant[images] = (
                    result["docker_cache_params"]["url"]
                    + result["docker_cache_params"]["github_prefix"]
                    + "/".join(participant[images].split("/")[1:])
                )
            elif constants.CONTAINER_REGISTRY.gcr in participant[images]:
                participant[images] = (
                    result["docker_cache_params"]["url"]
                    + result["docker_cache_params"]["google_prefix"]
                    + "/".join(participant[images].split("/")[1:])
                )
            elif participant[images].startswith("ethpandaops/"):
                # Handle ethpandaops images (including devnet-modified ones)
                participant[images] = (
                    result["docker_cache_params"]["url"]
                    + result["docker_cache_params"]["dockerhub_prefix"]
                    + participant[images]
                )
            elif constants.CONTAINER_REGISTRY.dockerhub in participant[images]:
                participant[images] = (
                    result["docker_cache_params"]["url"]
                    + result["docker_cache_params"]["dockerhub_prefix"]
                    + participant[images]
                )
            else:
                plan.print(
                    "Using local client image instead of docker cache for {0} for participant {1}".format(
                        images, index + 1
                    )
                )

    for tooling_image_key in tooling_overridable_image:
        image_parts = tooling_image_key.split(".")
        if (
            result[image_parts[0]][image_parts[1]] != None
            and result["docker_cache_params"]["url"]
            in result[image_parts[0]][image_parts[1]]
        ):
            break
        elif (
            result[image_parts[0]][image_parts[1]] != None
            and constants.CONTAINER_REGISTRY.ghcr
            in result[image_parts[0]][image_parts[1]]
        ):
            result[image_parts[0]][image_parts[1]] = (
                result["docker_cache_params"]["url"]
                + result["docker_cache_params"]["github_prefix"]
                + "/".join(result[image_parts[0]][image_parts[1]].split("/")[1:])
            )
        elif (
            result[image_parts[0]][image_parts[1]] != None
            and constants.CONTAINER_REGISTRY.gcr
            in result[image_parts[0]][image_parts[1]]
        ):
            result[image_parts[0]][image_parts[1]] = (
                result["docker_cache_params"]["url"]
                + result["docker_cache_params"]["google_prefix"]
                + "/".join(result[image_parts[0]][image_parts[1]].split("/")[1:])
            )
        elif (
            result[image_parts[0]][image_parts[1]] != None
            and constants.CONTAINER_REGISTRY.dockerhub
            in result[image_parts[0]][image_parts[1]]
        ):
            result[image_parts[0]][image_parts[1]] = (
                result["docker_cache_params"]["url"]
                + result["docker_cache_params"]["dockerhub_prefix"]
                + result[image_parts[0]][image_parts[1]]
            )
        else:
            plan.print(
                "Using local tooling image instead of docker cache for {0}".format(
                    tooling_image_key
                )
            )


def get_default_ethereum_genesis_generator_params():
    return {
        "image": constants.DEFAULT_ETHEREUM_GENESIS_GENERATOR_IMAGE,
        "extra_env": {},
    }


def get_default_state_actor_params():
    return {
        # Write each EL's database with state-actor
        "enabled": False,
        # state-actor image per EL type
        "images": dict(constants.DEFAULT_STATE_ACTOR_IMAGES),
        # Database size budget for synthetic state, such as "10GB"
        "target_size": "",
        # state-actor --spec entities, such as {"entities": [...]}
        "spec": {},
        "seed": 1,
        "extra_args": [],
    }


def get_devnet_image_tag(network_name, original_image):
    if "devnet" not in network_name:
        return original_image

    # For devnet networks, convert all client images to ethpandaops
    if "/" in original_image:
        # Extract just the image name (everything after the last /)
        image_name_with_tag = original_image.split("/")[-1]
        if ":" in image_name_with_tag:
            image_name = image_name_with_tag.split(":")[0]
        else:
            image_name = image_name_with_tag

        # Special case: ethereum/client-go should become ethpandaops/geth
        if image_name == "client-go":
            image_name = "geth"
        # Special case: gcr.io/offchainlabs/prysm/beacon-chain should become ethpandaops/prysm-beacon-chain
        elif image_name == "beacon-chain" and "prysm" in original_image:
            image_name = "prysm-beacon-chain"
        # Special case: gcr.io/offchainlabs/prysm/validator should become ethpandaops/prysm-validator
        elif image_name == "validator" and "prysm" in original_image:
            image_name = "prysm-validator"

        return "ethpandaops/{0}:{1}".format(image_name, network_name)
    else:
        # Handle edge case where there's no registry prefix
        if ":" in original_image:
            image_name = original_image.split(":")[0]
        else:
            image_name = original_image
        return "ethpandaops/{0}:{1}".format(image_name, network_name)


DEVNET_EXCLUDED_CLIENTS = {
    "teku": "ethpandaops/teku:master",
    "besu": "ethpandaops/besu:main",
}


def get_devnet_modified_images(network_name, default_images):
    if "devnet" not in network_name:
        return default_images

    modified_images = {}
    for client_type, image in default_images.items():
        if client_type in DEVNET_EXCLUDED_CLIENTS:
            modified_images[client_type] = DEVNET_EXCLUDED_CLIENTS[client_type]
        else:
            modified_images[client_type] = get_devnet_image_tag(network_name, image)

    return modified_images
