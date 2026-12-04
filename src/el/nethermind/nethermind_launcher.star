shared_utils = import_module("../../shared_utils/shared_utils.star")
input_parser = import_module("../../package_io/input_parser.star")
el_context = import_module("../../el/el_context.star")
el_admin_node_info = import_module("../../el/el_admin_node_info.star")
el_shared = import_module("../el_shared.star")
node_metrics = import_module("../../node_metrics_info.star")
constants = import_module("../../package_io/constants.star")

# The dirpath of the execution data directory on the client container
EXECUTION_DATA_DIRPATH_ON_CLIENT_CONTAINER = "/data/nethermind/execution-data"

METRICS_PATH = "/metrics"

RPC_PORT_NUM = 8545
WS_PORT_NUM = 8546
DISCOVERY_PORT_NUM = 30303
ENGINE_RPC_PORT_NUM = 8551
METRICS_PORT_NUM = 9001

VERBOSITY_LEVELS = {
    constants.GLOBAL_LOG_LEVEL.error: "ERROR",
    constants.GLOBAL_LOG_LEVEL.warn: "WARN",
    constants.GLOBAL_LOG_LEVEL.info: "INFO",
    constants.GLOBAL_LOG_LEVEL.debug: "DEBUG",
    constants.GLOBAL_LOG_LEVEL.trace: "TRACE",
}


def get_config(
    plan,
    launcher,
    participant,
    service_name,
    existing_el_clients,
    cl_client_name,
    global_log_level,
    persistent,
    tolerations,
    node_selectors,
    port_publisher,
    participant_index,
    network_params,
    extra_files_artifacts,
    bootnodoor_el_enr=None,
    el_binary_artifact=None,
    otel_otlp_grpc_url=None,
):
    log_level = input_parser.get_client_log_level_or_default(
        participant.el_log_level, global_log_level, VERBOSITY_LEVELS
    )

    public_ports = {}
    public_ports_for_component = None
    if port_publisher.el_enabled:
        public_ports_for_component = shared_utils.get_public_ports_for_component(
            "el", port_publisher, participant_index
        )
        public_ports = el_shared.get_general_el_public_port_specs(
            public_ports_for_component
        )
        additional_public_port_assignments = {
            constants.RPC_PORT_ID: public_ports_for_component[3],
            constants.WS_PORT_ID: public_ports_for_component[4],
        }
        public_ports.update(
            shared_utils.get_port_specs(additional_public_port_assignments)
        )

    discovery_port_tcp, discovery_port_udp = el_shared.get_discovery_ports(
        public_ports_for_component, DISCOVERY_PORT_NUM
    )

    used_port_assignments = {
        constants.UDP_DISCOVERY_PORT_ID: discovery_port_udp,
        constants.TCP_DISCOVERY_PORT_ID: discovery_port_tcp,
        constants.ENGINE_RPC_PORT_ID: ENGINE_RPC_PORT_NUM,
        constants.RPC_PORT_ID: RPC_PORT_NUM,
        constants.WS_PORT_ID: WS_PORT_NUM,
        constants.METRICS_PORT_ID: METRICS_PORT_NUM,
    }
    used_ports = shared_utils.get_port_specs(used_port_assignments)

    cmd = [
        "--log=" + log_level,
        "--datadir=" + EXECUTION_DATA_DIRPATH_ON_CLIENT_CONTAINER,
        "--Init.WebSocketsEnabled=true",
        "--JsonRpc.Enabled=true",
        "--JsonRpc.EnabledModules=net,eth,consensus,subscribe,web3,admin,debug,txpool,trace,testing",
        "--JsonRpc.Host=0.0.0.0",
        "--JsonRpc.Port={0}".format(RPC_PORT_NUM),
        "--JsonRpc.WebSocketsPort={0}".format(WS_PORT_NUM),
        "--JsonRpc.EngineHost=0.0.0.0",
        "--JsonRpc.EnginePort={0}".format(ENGINE_RPC_PORT_NUM),
        "--Network.ExternalIp={0}".format(port_publisher.el_nat_exit_ip),
        "--Network.DiscoveryPort={0}".format(discovery_port_tcp),
        "--Network.P2PPort={0}".format(discovery_port_tcp),
        "--Discovery.DiscoveryVersion=V5",
        "--JsonRpc.JwtSecretFile=" + constants.JWT_MOUNT_PATH_ON_CONTAINER,
        "--Metrics.Enabled=true",
        "--Metrics.ExposePort={0}".format(METRICS_PORT_NUM),
        "--Metrics.ExposeHost=0.0.0.0",
    ]

    # Configure storage type - nethermind defaults to hybrid pruning, use None mode for archive
    if participant.el_storage_type == "archive":
        cmd.append("--Pruning.Mode=None")
    elif participant.checkpoint_sync_enabled:
        cmd.append("--Sync.SnapSync=true")

    if network_params.gas_limit > 0:
        cmd.append("--Blocks.TargetBlockGasLimit={0}".format(network_params.gas_limit))

    if constants.NETWORK_NAME.shadowfork in network_params.network:
        cmd.append(
            "--Init.ChainSpecPath=" + constants.GENESIS_JSON_MOUNT_PATH_ON_CONTAINER
        )
        cmd.append("--config=" + network_params.network.split("-")[0])
        cmd.append("--Init.BaseDbPath=" + network_params.network.split("-")[0])
    elif network_params.network not in constants.PUBLIC_NETWORKS:
        cmd.append("--config=none")
        cmd.append(
            "--Init.ChainSpecPath=" + constants.GENESIS_JSON_MOUNT_PATH_ON_CONTAINER
        )

        # Configure block timing to match consensus layer
        if network_params.seconds_per_slot and network_params.seconds_per_slot != 12:
            cmd.append(
                "--Blocks.SecondsPerSlot={0}".format(network_params.seconds_per_slot)
            )
    else:
        cmd.append("--config=" + network_params.network)

    # Handle bootnode configuration with bootnodoor_el_enr override
    bootnode_arg = el_shared.get_bootnode_arg(
        plan,
        launcher,
        network_params.network,
        existing_el_clients,
        bootnodoor_el_enr,
        "--Discovery.Bootnodes=",
    )
    if bootnode_arg != None:
        cmd.append(bootnode_arg)

    if len(participant.el_extra_params) > 0:
        # this is a repeated<proto type>, we convert it into Starlark
        cmd.extend([param for param in participant.el_extra_params])

    files = {
        constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: launcher.el_cl_genesis_data.files_artifact_uuid,
        constants.JWT_MOUNTPOINT_ON_CLIENTS: launcher.jwt_file,
    }

    if persistent:
        files[
            EXECUTION_DATA_DIRPATH_ON_CLIENT_CONTAINER
        ] = el_shared.get_persistent_data_directory(
            participant,
            service_name,
            network_params.network,
            constants.EL_TYPE.nethermind,
        )

    # Add extra mounts - automatically handle file uploads
    processed_mounts = shared_utils.process_extra_mounts(
        plan, participant.el_extra_mounts, extra_files_artifacts
    )
    for mount_path, artifact in processed_mounts.items():
        files[mount_path] = artifact

    el_shared.mount_el_binary_artifact(files, el_binary_artifact)

    env_vars = shared_utils.with_otel_env_vars(
        participant.el_extra_env_vars,
        otel_otlp_grpc_url,
        service_name,
    )
    config_args = {
        "image": participant.el_image,
        "ports": used_ports,
        "public_ports": public_ports,
        "publish_udp": port_publisher.el_enabled,
        "cmd": cmd,
        "files": files,
        "private_ip_address_placeholder": constants.PRIVATE_IP_ADDRESS_PLACEHOLDER,
        "env_vars": env_vars,
        "labels": shared_utils.label_maker(
            client=constants.EL_TYPE.nethermind,
            client_type=constants.CLIENT_TYPES.el,
            image=participant.el_image[-constants.MAX_LABEL_LENGTH :],
            connected_client=cl_client_name,
            extra_labels=participant.el_extra_labels
            | {constants.NODE_INDEX_LABEL_KEY: str(participant_index + 1)},
            supernode=participant.supernode,
        ),
        "tolerations": tolerations,
        "node_selectors": node_selectors,
    }

    if launcher.el_cl_genesis_data.eip8141_at_bogota:
        patched_genesis_path = "/tmp/genesis.json"
        quoted_args = " ".join(
            [
                "'"
                + arg.replace(
                    constants.GENESIS_JSON_MOUNT_PATH_ON_CONTAINER, patched_genesis_path
                )
                + "'"
                for arg in cmd
            ]
        )
        if el_binary_artifact != None:
            launch = "cp /opt/bin/{0} /nethermind/nethermind && exec /nethermind/nethermind {1}".format(
                el_binary_artifact.filename, quoted_args
            )
        else:
            launch = "if [ -x ./entrypoint.sh ]; then exec ./entrypoint.sh {0}; else exec ./nethermind {0}; fi".format(
                quoted_args
            )
        script = (
            "T=$(grep -o '\"bogotaTime\": *[0-9]*' {0} | grep -o '[0-9]*$'); "
            + '[ -n "$T" ] || {{ echo "no bogotaTime in {0}"; exit 1; }}; '
            + 'sed "s/\\"config\\": *{{/\\"config\\": {{\\"bogotaDevnet2Time\\": $T, \\"eip8141PrototypeTime\\": $T, \\"eip8250PrototypeTime\\": $T, \\"eip8272PrototypeTime\\": $T,/" {0} > {1}; '
            + 'echo "eip8141/8250/8272PrototypeTime=$T"; grep -oE "eip8(141|250|272)PrototypeTime[^0-9]*[0-9]+" {1}; '
        ).format(
            constants.GENESIS_JSON_MOUNT_PATH_ON_CONTAINER,
            patched_genesis_path,
        ) + launch
        config_args["entrypoint"] = ["sh", "-c"]
        config_args["cmd"] = [script]
    else:
        el_shared.apply_el_binary_override(
            config_args,
            el_binary_artifact,
            "/nethermind/nethermind",
            "/nethermind/nethermind",
            cmd,
        )

    el_shared.apply_resource_limits(config_args, participant)
    return ServiceConfig(**config_args)


def get_el_context(
    plan,
    service_name,
    service,
    launcher,
):
    enode, enr = el_admin_node_info.get_enode_enr_for_node(
        plan, service_name, constants.RPC_PORT_ID
    )

    metrics_url = "{0}:{1}".format(service.name, METRICS_PORT_NUM)
    nethermind_metrics_info = node_metrics.new_node_metrics_info(
        service_name, METRICS_PATH, metrics_url
    )

    http_url = "http://{0}:{1}".format(service.name, RPC_PORT_NUM)
    ws_url = "ws://{0}:{1}".format(service.name, WS_PORT_NUM)

    return el_context.new_el_context(
        client_name="nethermind",
        enode=enode,
        enr=enr,
        dns_name=service.name,
        rpc_port_num=RPC_PORT_NUM,
        ws_port_num=WS_PORT_NUM,
        engine_rpc_port_num=ENGINE_RPC_PORT_NUM,
        rpc_http_url=http_url,
        ws_url=ws_url,
        service_name=service_name,
        el_metrics_info=[nethermind_metrics_info],
        ip_addr=service.ip_address,
    )


def new_nethermind_launcher(el_cl_genesis_data, jwt_file):
    return struct(
        el_cl_genesis_data=el_cl_genesis_data,
        jwt_file=jwt_file,
    )
