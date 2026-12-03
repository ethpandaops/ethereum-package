el_cl_genesis_data_generator = import_module(
    "./prelaunch_data_generator/el_cl_genesis/el_cl_genesis_generator.star"
)

input_parser = import_module("./package_io/input_parser.star")
shared_utils = import_module("./shared_utils/shared_utils.star")
static_files = import_module("./static_files/static_files.star")
constants = import_module("./package_io/constants.star")

ethereum_metrics_exporter = import_module(
    "./ethereum_metrics_exporter/ethereum_metrics_exporter_launcher.star"
)

participant_module = import_module("./participant.star")

xatu_sentry = import_module("./xatu_sentry/xatu_sentry_launcher.star")
launch_ephemery = import_module("./network_launcher/ephemery.star")
launch_public_network = import_module("./network_launcher/public_network.star")
launch_devnet = import_module("./network_launcher/devnet.star")
launch_kurtosis = import_module("./network_launcher/kurtosis.star")
launch_shadowfork = import_module("./network_launcher/shadowfork.star")
launch_remote_enclave = import_module("./network_launcher/remote_enclave.star")

el_client_launcher = import_module("./el/el_launcher.star")
cl_client_launcher = import_module("./cl/cl_launcher.star")
vc = import_module("./vc/vc_launcher.star")
fast_forward = import_module("./fast_forward/fast_forward.star")
vc_shared = import_module("./vc/vc_shared.star")
vc_context_l = import_module("./vc/vc_context.star")
node_metrics = import_module("./node_metrics_info.star")
remote_signer = import_module("./remote_signer/remote_signer_launcher.star")

beacon_snooper = import_module("./snooper/snooper_beacon_launcher.star")
snooper_el_launcher = import_module("./snooper/snooper_el_launcher.star")
blobber_launcher = import_module("./blobber/blobber_launcher.star")
cl_context_module = import_module("./cl/cl_context.star")
bootnodoor_launcher = import_module("./bootnodoor/bootnodoor_launcher.star")


def launch_participant_network(
    plan,
    args_with_right_defaults,
    network_params,
    jwt_file,
    keymanager_file,
    persistent,
    xatu_sentry_params,
    global_tolerations,
    global_node_selectors,
    keymanager_enabled,
    parallel_keystore_generation,
    extra_files_artifacts,
    tempo_otlp_grpc_url,
    otel_otlp_grpc_url,
    otel_otlp_http_traces_url,
    backend,
):
    network_id = network_params.network_id
    num_participants = len(args_with_right_defaults.participants)
    total_number_of_validator_keys = 0
    latest_block = ""
    global_other_index = 0
    if (
        network_params.network == constants.NETWORK_NAME.kurtosis
        or constants.NETWORK_NAME.shadowfork in network_params.network
    ):
        if (
            constants.NETWORK_NAME.shadowfork in network_params.network
        ):  # shadowfork requires some preparation
            latest_block, network_id = launch_shadowfork.shadowfork_prep(
                plan,
                network_params,
                args_with_right_defaults.participants,
                global_tolerations,
                global_node_selectors,
            )

        # We are running a kurtosis or shadowfork network
        (
            total_number_of_validator_keys,
            ethereum_genesis_generator_image,
            final_genesis_timestamp,
            validator_data,
        ) = launch_kurtosis.launch(
            plan, network_params, args_with_right_defaults, parallel_keystore_generation
        )

        el_cl_genesis_config_template = read_file(
            static_files.EL_CL_GENESIS_GENERATION_CONFIG_TEMPLATE_FILEPATH
        )

        el_cl_genesis_additional_contracts_template = read_file(
            static_files.EL_CL_GENESIS_ADDITIONAL_CONTRACTS_TEMPLATE_FILEPATH
        )

        # Temporary hack while FOCIL is kept separate from frames: if
        # network_params.frames_enabled is set or any participant runs a
        # "frame" or "bogota" image, disable the Heze fork on the CL side
        # (FRAMES_ENABLED=true) while the EL still activates bogota at
        # HEZE_FORK_EPOCH.
        frames_enabled = network_params.frames_enabled
        for participant in args_with_right_defaults.participants:
            images = [participant.el_image, participant.cl_image, participant.vc_image]
            if any([tag in image for image in images for tag in ("frame", "bogota")]):
                frames_enabled = True
                break

        el_cl_data = el_cl_genesis_data_generator.generate_el_cl_genesis_data(
            plan,
            ethereum_genesis_generator_image,
            args_with_right_defaults.ethereum_genesis_generator_params,
            el_cl_genesis_config_template,
            el_cl_genesis_additional_contracts_template,
            final_genesis_timestamp,
            network_params,
            total_number_of_validator_keys,
            latest_block.files_artifacts[0] if latest_block != "" else "",
            frames_enabled,
            global_tolerations,
            global_node_selectors,
        )
    elif network_params.network.startswith(constants.NETWORK_NAME.remote_enclave):
        # We are syncing from another running kurtosis enclave
        (
            el_cl_data,
            final_genesis_timestamp,
            network_id,
            validator_data,
        ) = launch_remote_enclave.launch(
            plan,
            network_params.network,
            global_tolerations,
            global_node_selectors,
            network_params.preregistered_validator_keys_mnemonic,
            args_with_right_defaults.participants,
            args_with_right_defaults.docker_cache_params,
        )
        for participant in args_with_right_defaults.participants:
            total_number_of_validator_keys += participant.validator_count
    elif network_params.network == constants.NETWORK_NAME.ephemery:
        # We are running an ephemery network
        (
            el_cl_data,
            final_genesis_timestamp,
            network_id,
            validator_data,
        ) = launch_ephemery.launch(plan, global_tolerations, global_node_selectors)
    elif (
        network_params.network in constants.PUBLIC_NETWORKS
        and network_params.network != constants.NETWORK_NAME.ephemery
    ):
        # We are running a public network
        (
            el_cl_data,
            final_genesis_timestamp,
            network_id,
            validator_data,
        ) = launch_public_network.launch(
            plan,
            args_with_right_defaults.participants,
            network_params,
            global_tolerations,
            global_node_selectors,
        )
    else:
        # We are running a devnet
        (
            el_cl_data,
            final_genesis_timestamp,
            network_id,
            validator_data,
        ) = launch_devnet.launch(
            plan,
            network_params.network,
            network_params.devnet_repo,
            global_tolerations,
            global_node_selectors,
        )

    # Launch bootnodoor if configured
    bootnodoor_enr = None
    bootnodoor_enode = None
    bootnodoor_el_enr = None
    if "bootnodoor" in args_with_right_defaults.additional_services:
        plan.print("Launching bootnodoor as bootnode service")
        args_with_right_defaults.additional_services.remove("bootnodoor")
        (
            bootnodoor_enr,
            bootnodoor_enode,
            bootnodoor_el_enr,
        ) = bootnodoor_launcher.launch_bootnodoor(
            plan,
            args_with_right_defaults.bootnodoor_params,
            el_cl_data,
            network_params,
            global_node_selectors,
            global_tolerations,
            args_with_right_defaults.docker_cache_params,
            args_with_right_defaults.port_publisher,
            # Index past the remaining additional services so public ports don't collide
            len(args_with_right_defaults.additional_services),
            backend,
        )
        plan.print("Bootnodoor launched with CL ENR: {0}".format(bootnodoor_enr))
        plan.print("Bootnodoor launched with ENODE: {0}".format(bootnodoor_enode))
        plan.print("Bootnodoor launched with EL ENR: {0}".format(bootnodoor_el_enr))

    # Upload binary artifacts when both binary_path and force_restart are enabled
    binary_artifacts = {}
    for index, participant in enumerate(args_with_right_defaults.participants):
        participant_binaries = {}
        for bin_type, bin_path, force_restart in [
            ("el", participant.el_binary_path, participant.el_force_restart),
            ("cl", participant.cl_binary_path, participant.cl_force_restart),
            ("vc", participant.vc_binary_path, participant.vc_force_restart),
        ]:
            if bin_path and force_restart:
                participant_binaries[bin_type] = struct(
                    artifact=plan.upload_files(
                        src="../" + bin_path,
                        name="{0}-binary-{1}".format(bin_type, index + 1),
                    ),
                    filename=bin_path.split("/")[-1],
                )
        if participant_binaries:
            binary_artifacts[index] = participant_binaries

    # Launch all execution layer clients
    all_el_contexts = el_client_launcher.launch(
        plan,
        network_params,
        el_cl_data,
        jwt_file,
        args_with_right_defaults.participants,
        args_with_right_defaults.global_log_level,
        global_node_selectors,
        global_tolerations,
        persistent,
        network_id,
        num_participants,
        args_with_right_defaults.port_publisher,
        args_with_right_defaults.mev_type,
        args_with_right_defaults.mev_params,
        extra_files_artifacts,
        bootnodoor_enode,
        bootnodoor_el_enr,
        binary_artifacts,
        otel_otlp_grpc_url,
    )

    # Optional pause so ELs can be fed over the Engine API before any CL boots from a remote checkpoint.
    if network_params.network.startswith(
        constants.NETWORK_NAME.remote_enclave
    ) and args_with_right_defaults.checkpoint_sync_url.startswith("http"):
        plan.run_sh(
            name="ff-el-feed-gate",
            description="Waiting for {0}/ff/ready before launching CLs".format(
                args_with_right_defaults.checkpoint_sync_url
            ),
            run="until wget -qO- {0}/ff/ready; do sleep 1; done".format(
                args_with_right_defaults.checkpoint_sync_url
            ),
            image="alpine:3.20",
            wait="20m",
        )

    if args_with_right_defaults.fast_forward.history == "checkpoint":
        fast_forward.generate_checkpoint(
            plan,
            args_with_right_defaults.fast_forward,
            network_params,
            el_cl_data,
            jwt_file,
            all_el_contexts,
            args_with_right_defaults.participants,
            total_number_of_validator_keys,
        )

    # Launch all consensus layer clients
    prysm_password_relative_filepath = (
        validator_data.prysm_password_relative_filepath
        if total_number_of_validator_keys > 0
        else None
    )
    prysm_password_artifact_uuid = (
        validator_data.prysm_password_artifact_uuid
        if total_number_of_validator_keys > 0
        else None
    )

    (
        all_cl_contexts,
        all_snooper_el_engine_contexts,
        preregistered_validator_keys_for_nodes,
        global_other_index,
        blobber_configs_with_contexts,
    ) = cl_client_launcher.launch(
        plan,
        network_params,
        el_cl_data,
        jwt_file,
        keymanager_file,
        args_with_right_defaults,
        all_el_contexts,
        global_node_selectors,
        global_tolerations,
        persistent,
        tempo_otlp_grpc_url,
        otel_otlp_grpc_url,
        otel_otlp_http_traces_url,
        num_participants,
        validator_data,
        prysm_password_relative_filepath,
        prysm_password_artifact_uuid,
        global_other_index,
        extra_files_artifacts,
        backend,
        bootnodoor_enr,
        binary_artifacts,
    )

    # Stop beacon nodes for participants with skip_start enabled
    for index, participant in enumerate(args_with_right_defaults.participants):
        if participant.skip_start:
            cl_context = all_cl_contexts[index]
            plan.print(
                "Stopping beacon node {0} due to skip_start flag".format(
                    cl_context.beacon_service_name
                )
            )
            plan.stop_service(cl_context.beacon_service_name)

    # Launch all blobbers after all CLs are up
    cl_context_to_blobber_url = {}
    if len(blobber_configs_with_contexts) > 0:
        plan.print("Launching blobbers for CL clients that have them enabled")
        for config in blobber_configs_with_contexts:
            blobber = blobber_launcher.launch(
                plan,
                config.blobber_config.service_name,
                config.blobber_config.node_keystore_files,
                config.blobber_config.beacon_http_url,
                config.participant,
                config.blobber_config.node_selectors,
                global_tolerations,
            )

            # Store the blobber URL mapping
            blobber_http_url = "http://{0}:{1}".format(
                blobber.dns_name, blobber.port_num
            )
            cl_context_to_blobber_url[
                config.cl_context.beacon_service_name
            ] = blobber_http_url

    # Helper function to get cl_context with blobber URL if available
    def get_cl_context_with_blobber_url(cl_context):
        beacon_service_name = cl_context.beacon_service_name
        effective_beacon_url = cl_context_to_blobber_url.get(
            beacon_service_name, cl_context.beacon_http_url
        )

        if effective_beacon_url == cl_context.beacon_http_url:
            # No blobber, return original context
            return cl_context

        # Create a new cl_context with the blobber URL
        return cl_context_module.new_cl_context(
            client_name=cl_context.client_name,
            enr=cl_context.enr,
            ip_addr=cl_context.ip_addr,
            http_port=cl_context.http_port,
            beacon_http_url=effective_beacon_url,
            cl_nodes_metrics_info=cl_context.cl_nodes_metrics_info,
            beacon_service_name=cl_context.beacon_service_name,
            beacon_grpc_url=cl_context.beacon_grpc_url,
            multiaddr=cl_context.multiaddr,
            peer_id=cl_context.peer_id,
            snooper_enabled=cl_context.snooper_enabled,
            snooper_el_engine_context=cl_context.snooper_el_engine_context,
            validator_keystore_files_artifact_uuid=cl_context.validator_keystore_files_artifact_uuid,
            supernode=cl_context.supernode,
        )

    ethereum_metrics_exporter_context = None
    all_ethereum_metrics_exporter_contexts = []
    all_xatu_sentry_contexts = []
    all_vc_contexts = []
    all_remote_signer_contexts = []
    all_snooper_beacon_contexts = []
    all_snooper_el_rpc_contexts = []
    # Some CL clients cannot run validator clients in the same process and need
    # a separate validator client
    _cls_that_need_separate_vc = [
        constants.CL_TYPE.prysm,
        constants.CL_TYPE.lodestar,
        constants.CL_TYPE.lighthouse,
        constants.CL_TYPE.silver,
        constants.CL_TYPE.ethlambda,
    ]

    current_vc_index = 0
    if not args_with_right_defaults.participants:
        fail("No participants configured")

    ff_handover = None
    if args_with_right_defaults.fast_forward.enabled:
        ff_handover = fast_forward.new_handover(
            plan,
            args_with_right_defaults.fast_forward,
            args_with_right_defaults.participants,
        )

    vc_service_configs = {}
    vc_service_info = {}
    for index, participant in enumerate(args_with_right_defaults.participants):
        el_type = participant.el_type
        cl_type = participant.cl_type
        vc_type = participant.vc_type
        remote_signer_type = participant.remote_signer_type
        index_str = shared_utils.zfill_custom(
            index + 1, len(str(len(args_with_right_defaults.participants)))
        )
        el_context = all_el_contexts[index] if index < len(all_el_contexts) else None
        cl_context = all_cl_contexts[index] if index < len(all_cl_contexts) else None

        node_selectors = input_parser.get_client_node_selectors(
            participant.node_selectors,
            global_node_selectors,
        )
        if participant.ethereum_metrics_exporter_enabled and el_context != None:
            pair_name = "{0}-{1}-{2}".format(index_str, cl_type, el_type)

            ethereum_metrics_exporter_service_name = (
                "ethereum-metrics-exporter-{0}".format(pair_name)
            )

            ethereum_metrics_exporter_context = ethereum_metrics_exporter.launch(
                plan,
                pair_name,
                ethereum_metrics_exporter_service_name,
                el_context,
                get_cl_context_with_blobber_url(cl_context),
                node_selectors,
                global_tolerations,
                args_with_right_defaults.port_publisher,
                global_other_index,
                args_with_right_defaults.docker_cache_params,
                persistent,
            )
            global_other_index += 1
            plan.print(
                "Successfully added {0} ethereum metrics exporter participants".format(
                    ethereum_metrics_exporter_context
                )
            )

            all_ethereum_metrics_exporter_contexts.append(
                ethereum_metrics_exporter_context
            )

            xatu_sentry_context = None

        if participant.xatu_sentry_enabled:
            if el_type == constants.EL_TYPE.none:
                pair_name = "{0}-{1}".format(index_str, cl_type)
            else:
                pair_name = "{0}-{1}-{2}".format(index_str, cl_type, el_type)

            xatu_sentry_service_name = "xatu-sentry-{0}".format(pair_name)

            xatu_sentry_context = xatu_sentry.launch(
                plan,
                xatu_sentry_service_name,
                get_cl_context_with_blobber_url(cl_context),
                xatu_sentry_params,
                network_params,
                pair_name,
                node_selectors,
                global_tolerations,
            )
            plan.print(
                "Successfully added {0} xatu sentry participants".format(
                    xatu_sentry_context
                )
            )

            all_xatu_sentry_contexts.append(xatu_sentry_context)

        # Create snooper RPC context for all participants if snooper is enabled
        snooper_el_rpc_context = None
        if participant.snooper_enabled and el_context != None:
            snooper_service_name = "snooper-rpc-{0}-{1}".format(
                index_str,
                el_type,
            )
            snooper_el_rpc_context = snooper_el_launcher.launch_snooper(
                plan,
                snooper_service_name,
                el_context,
                node_selectors,
                global_tolerations,
                args_with_right_defaults.port_publisher,
                global_other_index,
                args_with_right_defaults.docker_cache_params,
                args_with_right_defaults.snooper_params,
            )
            global_other_index += 1
            plan.print(
                "Successfully added {0} snooper RPC participants".format(
                    snooper_el_rpc_context
                )
            )

        all_snooper_el_rpc_contexts.append(snooper_el_rpc_context)
        plan.print("Successfully added {0} CL participants".format(num_participants))

        plan.print("Start adding validators for participant #{0}".format(index_str))
        if participant.use_separate_vc == None:
            # This should only be the case for the MEV participant,
            # the regular participants default to False/True
            all_vc_contexts.append(None)
            all_remote_signer_contexts.append(None)
            all_snooper_beacon_contexts.append(None)
            continue

        if cl_type in _cls_that_need_separate_vc and not participant.use_separate_vc:
            fail("{0} needs a separate validator client!".format(cl_type))

        if not participant.use_separate_vc:
            all_vc_contexts.append(None)
            all_remote_signer_contexts.append(None)
            all_snooper_beacon_contexts.append(None)
            continue

        plan.print(
            "Using separate validator client for participant #{0}".format(index_str)
        )

        vc_keystores = None
        if participant.validator_count != 0:
            vc_keystores = preregistered_validator_keys_for_nodes[index]

        vc_context = None
        remote_signer_context = None
        snooper_beacon_context = None
        snooper_el_rpc_context = None

        if participant.snooper_enabled:
            snooper_service_name = "snooper-beacon-{0}-{1}-{2}".format(
                index_str,
                cl_type,
                vc_type,
            )
            snooper_beacon_context = beacon_snooper.launch(
                plan,
                snooper_service_name,
                get_cl_context_with_blobber_url(cl_context),
                node_selectors,
                global_tolerations,
                args_with_right_defaults.port_publisher,
                global_other_index,
                args_with_right_defaults.docker_cache_params,
                args_with_right_defaults.snooper_params,
            )
            plan.print(
                "Successfully added {0} snooper participants".format(
                    snooper_beacon_context
                )
            )
            global_other_index += 1

        all_snooper_beacon_contexts.append(snooper_beacon_context)

        # Match cl_launcher naming: no el segment when EL_TYPE.none (cl-idx-cl vs cl-idx-cl-el).
        if el_type == constants.EL_TYPE.none:
            full_name = (
                "{0}-{1}-{2}".format(index_str, cl_type, vc_type)
                if participant.cl_type != participant.vc_type
                else "{0}-{1}".format(index_str, cl_type)
            )
        else:
            full_name = (
                "{0}-{1}-{2}-{3}".format(
                    index_str,
                    el_type,
                    cl_type,
                    vc_type,
                )
                if participant.cl_type != participant.vc_type
                else "{0}-{1}-{2}".format(
                    index_str,
                    el_type,
                    cl_type,
                )
            )

        if participant.use_remote_signer:
            remote_signer_context = remote_signer.launch(
                plan=plan,
                launcher=remote_signer.new_remote_signer_launcher(
                    el_cl_genesis_data=el_cl_data
                ),
                service_name="signer-{0}".format(full_name),
                remote_signer_type=remote_signer_type,
                image=participant.remote_signer_image,
                full_name="{0}-remote_signer".format(full_name),
                vc_type=vc_type,
                node_keystore_files=vc_keystores,
                participant=participant,
                global_tolerations=global_tolerations,
                node_selectors=node_selectors,
                port_publisher=args_with_right_defaults.port_publisher,
                remote_signer_index=current_vc_index,
            )

        all_remote_signer_contexts.append(remote_signer_context)
        if remote_signer_context and remote_signer_context.metrics_info:
            remote_signer_context.metrics_info["config"] = participant.prometheus_config

        service_name = "vc-{0}".format(full_name)
        vc_binary_artifact = binary_artifacts.get(index, {}).get("vc", None)
        vc_service_config = vc.get_vc_config(
            plan=plan,
            launcher=vc.new_vc_launcher(el_cl_genesis_data=el_cl_data),
            keymanager_file=keymanager_file,
            service_name=service_name,
            vc_type=vc_type,
            image=participant.vc_image,
            global_log_level=args_with_right_defaults.global_log_level,
            cl_context=get_cl_context_with_blobber_url(cl_context),
            all_cl_contexts=all_cl_contexts,
            remote_signer_context=remote_signer_context,
            full_name=full_name,
            snooper_enabled=participant.snooper_enabled,
            snooper_beacon_context=snooper_beacon_context,
            node_keystore_files=vc_keystores,
            participant=participant,
            prysm_password_relative_filepath=prysm_password_relative_filepath,
            prysm_password_artifact_uuid=prysm_password_artifact_uuid,
            global_tolerations=global_tolerations,
            node_selectors=node_selectors,
            network_params=network_params,
            port_publisher=args_with_right_defaults.port_publisher,
            vc_index=current_vc_index,
            extra_files_artifacts=extra_files_artifacts,
            tempo_otlp_grpc_url=tempo_otlp_grpc_url,
            otel_otlp_grpc_url=otel_otlp_grpc_url,
            vc_binary_artifact=vc_binary_artifact,
            ff_handover=fast_forward.handover_for(
                ff_handover, participant, cl_context.beacon_http_url
            ),
        )
        if vc_service_config == None:
            continue

        vc_service_configs[service_name] = vc_service_config
        vc_service_info[service_name] = {
            "client_name": vc_type,
            "participant_index": index,
            "participant": participant,
        }
        current_vc_index += 1

    if ff_handover != None:
        fast_forward.launch(
            plan,
            args_with_right_defaults.fast_forward,
            ff_handover,
            network_params,
            el_cl_data,
            jwt_file,
            all_el_contexts,
            all_cl_contexts,
            args_with_right_defaults.participants,
            total_number_of_validator_keys,
            struct(
                params=args_with_right_defaults.disruptoor_params,
                global_node_selectors=global_node_selectors,
                global_tolerations=global_tolerations,
                port_publisher=args_with_right_defaults.port_publisher,
                index=args_with_right_defaults.additional_services.index("disruptoor")
                if "disruptoor" in args_with_right_defaults.additional_services
                else 0,
                docker_cache_params=args_with_right_defaults.docker_cache_params,
            ),
        )

    # add vc's in parallel to speed package execution
    vc_services = shared_utils.add_services_with_force_restart(
        plan, vc_service_configs, vc_service_info, "vc_force_restart"
    )

    if ff_handover != None:
        fast_forward.load_in_process_keys(
            plan,
            args_with_right_defaults.fast_forward,
            all_cl_contexts,
            args_with_right_defaults.participants,
            validator_data,
        )
        fast_forward.confirm_delivered(plan)

    # Create VC contexts ordered by participant index
    vc_contexts_temp = {}
    for vc_service_name, vc_service in vc_services.items():
        vc_context = vc.get_vc_context(
            plan,
            vc_service_name,
            vc_service,
            vc_service_info[vc_service_name]["client_name"],
        )

        participant_index = vc_service_info[vc_service_name]["participant_index"]
        if vc_context and vc_context.metrics_info:
            vc_context.metrics_info["config"] = args_with_right_defaults.participants[
                participant_index
            ].prometheus_config

        vc_contexts_temp[participant_index] = vc_context

    # Convert to ordered list
    all_vc_contexts = []
    for i in range(len(args_with_right_defaults.participants)):
        if i in vc_contexts_temp:
            all_vc_contexts.append(vc_contexts_temp[i])
        else:
            all_vc_contexts.append(None)

    all_participants = []
    for index, participant in enumerate(args_with_right_defaults.participants):
        el_type = participant.el_type
        cl_type = participant.cl_type
        vc_type = participant.vc_type
        remote_signer_type = participant.remote_signer_type
        snooper_el_engine_context = None
        snooper_beacon_context = None
        snooper_el_rpc_context = None

        el_context = all_el_contexts[index] if index < len(all_el_contexts) else None
        cl_context = all_cl_contexts[index] if index < len(all_cl_contexts) else None
        vc_context = all_vc_contexts[index] if index < len(all_vc_contexts) else None

        remote_signer_context = (
            all_remote_signer_contexts[index]
            if index < len(all_remote_signer_contexts)
            else None
        )

        if participant.snooper_enabled:
            snooper_el_engine_context = (
                all_snooper_el_engine_contexts[index]
                if index < len(all_snooper_el_engine_contexts)
                else None
            )
            snooper_beacon_context = (
                all_snooper_beacon_contexts[index]
                if index < len(all_snooper_beacon_contexts)
                else None
            )
            snooper_el_rpc_context = (
                all_snooper_el_rpc_contexts[index]
                if index < len(all_snooper_el_rpc_contexts)
                else None
            )

        ethereum_metrics_exporter_context = None

        if participant.ethereum_metrics_exporter_enabled:
            ethereum_metrics_exporter_context = all_ethereum_metrics_exporter_contexts[
                index
            ]
        xatu_sentry_context = None

        if participant.xatu_sentry_enabled and index < len(all_xatu_sentry_contexts):
            xatu_sentry_context = all_xatu_sentry_contexts[index]

        participant_entry = participant_module.new_participant(
            el_type,
            cl_type,
            vc_type,
            remote_signer_type,
            el_context,
            cl_context,
            vc_context,
            remote_signer_context,
            snooper_el_engine_context,
            snooper_beacon_context,
            snooper_el_rpc_context,
            ethereum_metrics_exporter_context,
            xatu_sentry_context,
        )

        all_participants.append(participant_entry)

    return (
        all_participants,
        final_genesis_timestamp,
        el_cl_data.genesis_validators_root,
        el_cl_data.files_artifact_uuid,
        network_id,
        el_cl_data.osaka_time,
        el_cl_data.shadowfork_block_height,
    )
