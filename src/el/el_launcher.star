constants = import_module("../package_io/constants.star")
input_parser = import_module("../package_io/input_parser.star")
shared_utils = import_module("../shared_utils/shared_utils.star")
el_context_l = import_module("./el_context.star")
el_admin_node_info = import_module("./el_admin_node_info.star")
node_metrics = import_module("../node_metrics_info.star")
el_shared = import_module("./el_shared.star")
state_actor = import_module("../state_actor/state_actor.star")

geth = import_module("./geth/geth_launcher.star")
besu = import_module("./besu/besu_launcher.star")
erigon = import_module("./erigon/erigon_launcher.star")
nethermind = import_module("./nethermind/nethermind_launcher.star")
reth = import_module("./reth/reth_launcher.star")
ethereumjs = import_module("./ethereumjs/ethereumjs_launcher.star")
nimbus_eth1 = import_module("./nimbus-eth1/nimbus_launcher.star")
ethrex = import_module("./ethrex/ethrex_launcher.star")
fukuii = import_module("./fukuii/fukuii_launcher.star")


def launch(
    plan,
    network_params,
    el_cl_data,
    jwt_file,
    participants,
    global_log_level,
    global_node_selectors,
    global_tolerations,
    persistent,
    network_id,
    num_participants,
    port_publisher,
    mev_builder_type,
    mev_params,
    extra_files_artifacts={},
    bootnodoor_enode=None,
    bootnodoor_el_enr=None,
    binary_artifacts={},
    otel_otlp_grpc_url=None,
):
    el_launchers = {
        constants.EL_TYPE.geth: {
            "launcher": geth.new_geth_launcher(
                el_cl_data,
                jwt_file,
                network_id,
            ),
            "get_config": geth.get_config,
            "get_el_context": geth.get_el_context,
        },
        constants.EL_TYPE.besu: {
            "launcher": besu.new_besu_launcher(
                el_cl_data,
                jwt_file,
            ),
            "get_config": besu.get_config,
            "get_el_context": besu.get_el_context,
        },
        constants.EL_TYPE.erigon: {
            "launcher": erigon.new_erigon_launcher(
                el_cl_data,
                jwt_file,
                network_id,
            ),
            "get_config": erigon.get_config,
            "get_el_context": erigon.get_el_context,
        },
        constants.EL_TYPE.nethermind: {
            "launcher": nethermind.new_nethermind_launcher(
                el_cl_data,
                jwt_file,
            ),
            "get_config": nethermind.get_config,
            "get_el_context": nethermind.get_el_context,
        },
        constants.EL_TYPE.reth: {
            "launcher": reth.new_reth_launcher(
                el_cl_data,
                jwt_file,
            ),
            "get_config": reth.get_config,
            "get_el_context": reth.get_el_context,
        },
        constants.EL_TYPE.reth_builder: {
            "launcher": reth.new_reth_launcher(
                el_cl_data,
                jwt_file,
                builder_type=mev_builder_type,
                mev_params=mev_params,
            ),
            "get_config": reth.get_config,
            "get_el_context": reth.get_el_context,
        },
        constants.EL_TYPE.ethereumjs: {
            "launcher": ethereumjs.new_ethereumjs_launcher(
                el_cl_data,
                jwt_file,
            ),
            "get_config": ethereumjs.get_config,
            "get_el_context": ethereumjs.get_el_context,
        },
        constants.EL_TYPE.nimbus: {
            "launcher": nimbus_eth1.new_nimbus_launcher(
                el_cl_data,
                jwt_file,
            ),
            "get_config": nimbus_eth1.get_config,
            "get_el_context": nimbus_eth1.get_el_context,
        },
        constants.EL_TYPE.ethrex: {
            "launcher": ethrex.new_ethrex_launcher(
                el_cl_data,
                jwt_file,
            ),
            "get_config": ethrex.get_config,
            "get_el_context": ethrex.get_el_context,
        },
        constants.EL_TYPE.fukuii: {
            "launcher": fukuii.new_fukuii_launcher(
                el_cl_data,
                jwt_file,
            ),
            "get_config": fukuii.get_config,
            "get_el_context": fukuii.get_el_context,
        },
    }

    state_actor_data = el_cl_data.state_actor
    if state_actor_data != None:
        # state-actor writes each EL's database straight into its persistent
        # datadir, before any EL starts.
        persistent = True
        nodes = []
        for index, participant in enumerate(participants):
            if participant.el_type == constants.EL_TYPE.none:
                continue
            service_name = _el_service_name(participants, index, participant)
            nodes.append(
                struct(
                    service_name=service_name,
                    el_type=participant.el_type,
                    archive=_state_actor_archive(participant),
                    datadir=el_shared.get_persistent_data_directory(
                        participant,
                        service_name,
                        network_params.network,
                        participant.el_type,
                    ),
                    tolerations=shared_utils.get_tolerations(
                        specific_container_tolerations=participant.el_tolerations,
                        participant_tolerations=participant.tolerations,
                        global_tolerations=global_tolerations,
                    ),
                    node_selectors=input_parser.get_client_node_selectors(
                        participant.node_selectors,
                        global_node_selectors,
                    ),
                )
            )
        state_actor.generate_el_databases(plan, state_actor_data, nodes)

    all_el_contexts = []
    network_name = shared_utils.get_network_name(network_params.network)
    el_service_configs = {}
    el_participant_info = {}

    # Generic bootnode override - can be set from bootnodoor or any other bootnode service.
    # Discv5-only clients get the EL ENR; discv4-only ethereumjs keeps the enode.
    if bootnodoor_el_enr != None or bootnodoor_enode != None:
        plan.print(
            "Using bootnode override for all EL clients: ENR {0} / ENODE {1}".format(
                bootnodoor_el_enr, bootnodoor_enode
            )
        )

    for index, participant in enumerate(participants):
        cl_type = participant.cl_type
        el_type = participant.el_type

        # Do not append here: Nones must appear only in the final ordered list, after
        # parallel EL contexts are keyed by index (otherwise indices shift and CL gets
        # the wrong el_context for participants with EL after a CL-only participant).
        if el_type == constants.EL_TYPE.none:
            continue

        node_selectors = input_parser.get_client_node_selectors(
            participant.node_selectors,
            global_node_selectors,
        )
        tolerations = shared_utils.get_tolerations(
            specific_container_tolerations=participant.el_tolerations,
            participant_tolerations=participant.tolerations,
            global_tolerations=global_tolerations,
        )

        if el_type not in el_launchers:
            fail(
                "Unsupported launcher '{0}', need one of '{1}'".format(
                    el_type, ",".join(el_launchers.keys())
                )
            )

        el_launcher, get_config = (
            el_launchers[el_type]["launcher"],
            el_launchers[el_type]["get_config"],
        )

        el_service_name = _el_service_name(participants, index, participant)
        el_binary_artifact = binary_artifacts.get(index, {}).get("el", None)

        # ethereumjs is discv4-only and needs the enode; every other client is
        # discv5-only and needs the EL ENR
        el_bootnode_override = (
            bootnodoor_enode
            if el_type == constants.EL_TYPE.ethereumjs
            else bootnodoor_el_enr
        )

        if index == 0:
            # Launch the first participant serially so later participants can
            # use it as a bootnode.
            el_config = get_config(
                plan,
                el_launcher,
                participant,
                el_service_name,
                all_el_contexts,
                el_service_name.split("-")[3],
                global_log_level,
                persistent,
                tolerations,
                node_selectors,
                port_publisher,
                index,
                network_params,
                extra_files_artifacts,
                el_bootnode_override,
                el_binary_artifact,
                otel_otlp_grpc_url,
            )

            el_service = plan.add_service(
                el_service_name, el_config, force_update=participant.el_force_restart
            )

            el_context = el_launchers[el_type]["get_el_context"](
                plan,
                el_service_name,
                el_service,
                el_launcher,
            )

            # Add participant el additional prometheus metrics
            for metrics_info in el_context.el_metrics_info:
                if metrics_info != None:
                    metrics_info["config"] = participant.prometheus_config

            all_el_contexts.append(el_context)
        else:
            el_service_configs[el_service_name] = get_config(
                plan,
                el_launcher,
                participant,
                el_service_name,
                all_el_contexts,
                cl_type,
                global_log_level,
                persistent,
                tolerations,
                node_selectors,
                port_publisher,
                index,
                network_params,
                extra_files_artifacts,
                el_bootnode_override,
                el_binary_artifact,
                otel_otlp_grpc_url,
            )

            el_participant_info[el_service_name] = {
                "client_name": el_type,
                "supernode": participant.supernode,
                "participant_index": index,
                "participant": participant,
            }

    # add remainder of el's in parallel to speed package execution
    el_services = shared_utils.add_services_with_force_restart(
        plan, el_service_configs, el_participant_info, "el_force_restart"
    )

    # Create contexts ordered by participant index
    el_contexts_temp = {}
    for el_service_name, el_service in el_services.items():
        el_type = el_participant_info[el_service_name]["client_name"]
        participant_index = el_participant_info[el_service_name]["participant_index"]
        participant = el_participant_info[el_service_name]["participant"]
        get_el_context = el_launchers[el_type]["get_el_context"]

        el_context = get_el_context(
            plan,
            el_service_name,
            el_service,
            el_launchers[el_type]["launcher"],
        )

        # Add participant el additional prometheus metrics
        for metrics_info in el_context.el_metrics_info:
            if metrics_info != None:
                metrics_info["config"] = participant.prometheus_config

        el_contexts_temp[participant_index] = el_context

    el_context_for_participant_zero = None
    if len(participants) > 0 and participants[0].el_type != constants.EL_TYPE.none:
        if len(all_el_contexts) != 1:
            fail(
                "Internal error: expected one EL context after launching participant 0, got {0}".format(
                    len(all_el_contexts)
                )
            )
        el_context_for_participant_zero = all_el_contexts[0]

    ordered_el_contexts = []
    for i in range(len(participants)):
        if participants[i].el_type == constants.EL_TYPE.none:
            ordered_el_contexts.append(None)
        elif i == 0:
            ordered_el_contexts.append(el_context_for_participant_zero)
        elif i in el_contexts_temp:
            ordered_el_contexts.append(el_contexts_temp[i])
        else:
            fail(
                "Internal error: missing EL context for participant index {0}".format(i)
            )

    all_el_contexts = ordered_el_contexts

    plan.print("Successfully added {0} EL participants".format(num_participants))
    return all_el_contexts


# Whether the EL runs in archive mode, matching its launcher, so state-actor
# writes the archive metadata it boots from. Only geth and reth have archive
# writers; erigon's is a no-op.
def _state_actor_archive(participant):
    if participant.el_type == constants.EL_TYPE.geth:
        return (
            participant.el_storage_type == "archive"
            or "--gcmode=archive" in participant.el_extra_params
            or "--gcmode archive" in participant.el_extra_params
        )
    if participant.el_type == constants.EL_TYPE.reth:
        # reth runs archive unless it gets --full
        return participant.el_storage_type != "full"
    return False


def _el_service_name(participants, index, participant):
    # Zero-pad the index using the calculated zfill value
    index_str = shared_utils.zfill_custom(index + 1, len(str(len(participants))))
    return "el-{0}-{1}-{2}".format(index_str, participant.el_type, participant.cl_type)
