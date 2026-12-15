shared_utils = import_module("../../shared_utils/shared_utils.star")
input_parser = import_module("../../package_io/input_parser.star")

el_cl_genesis_data = import_module("./el_cl_genesis_data.star")

constants = import_module("../../package_io/constants.star")
state_actor = import_module("../../state_actor/state_actor.star")

GENESIS_VALUES_PATH = "/opt"
GENESIS_VALUES_FILENAME = "values.env"
GENESIS_CONTRACTS_FILENAME = "additional-contracts.json"
SHADOWFORK_FILEPATH = "/shadowfork"


def generate_el_cl_genesis_data(
    plan,
    image,
    genesis_generator_params,
    genesis_generation_config_yml_template,
    genesis_additional_contracts_yml_template,
    genesis_unix_timestamp,
    network_params,
    total_num_validator_keys_to_preregister,
    latest_block,
    state_actor_params,
    el_types,
    global_tolerations=[],
    global_node_selectors={},
):
    files = {}
    shadowfork_file = ""
    tolerations = shared_utils.get_tolerations(global_tolerations=global_tolerations)
    if latest_block != "":
        files[SHADOWFORK_FILEPATH] = latest_block
        shadowfork_file = SHADOWFORK_FILEPATH + "/latest_block.json"

    use_state_actor = state_actor.enabled(state_actor_params)
    template_data = new_env_file_for_el_cl_genesis_data(
        genesis_unix_timestamp,
        total_num_validator_keys_to_preregister,
        shadowfork_file,
        network_params,
        genesis_generator_params.extra_env,
        # The CL genesis builds on the genesis block state-actor wrote, which
        # the generator takes the same way as a shadowfork's base block.
        state_actor.GENESIS_BLOCK_FILEPATH if use_state_actor else "",
    )
    genesis_generation_template = shared_utils.new_template_and_data(
        genesis_generation_config_yml_template, template_data
    )

    additional_contracts_template_data = (
        new_additionsl_contracts_file_for_el_cl_genesis_data(
            network_params,
        )
    )
    additional_contracts_template = shared_utils.new_template_and_data(
        genesis_additional_contracts_yml_template, additional_contracts_template_data
    )

    genesis_values_and_dest_filepath = {}

    genesis_values_and_dest_filepath[
        GENESIS_VALUES_FILENAME
    ] = genesis_generation_template

    genesis_values_and_dest_filepath[
        GENESIS_CONTRACTS_FILENAME
    ] = additional_contracts_template

    genesis_generation_config_artifact_name = plan.render_templates(
        genesis_values_and_dest_filepath, "genesis-el-cl-env-file"
    )

    files[GENESIS_VALUES_PATH] = genesis_generation_config_artifact_name

    if use_state_actor:
        state_actor_output = state_actor.generate(
            plan,
            image,
            files,
            state_actor_params,
            network_params,
            tolerations,
            global_node_selectors,
        )
        files[state_actor.GENESIS_BLOCK_DIRPATH] = state_actor_output.genesis_block

    genesis_cmd = "cp /opt/values.env /config/values.env && ./entrypoint.sh all"
    if use_state_actor:
        genesis_cmd += " && " + state_actor.align_genesis_json_cmd(
            "/data/metadata/genesis.json"
        )
    genesis = plan.run_sh(
        name="run-generate-genesis",
        description="Creating genesis",
        run=genesis_cmd
        + " && mkdir /network-configs && mv /data/metadata/* /network-configs/ && mv /data/parsed /network-configs/parsed",
        image=image,
        files=files,
        store=[
            StoreSpec(src="/network-configs/", name="el_cl_genesis_data"),
            StoreSpec(
                src="/network-configs/genesis_validators_root.txt",
                name="genesis_validators_root",
            ),
        ],
        wait=None,
        tolerations=shared_utils.get_tolerations(global_tolerations=global_tolerations),
        node_selectors=global_node_selectors,
    )

    genesis_validators_root = plan.run_sh(
        name="read-genesis-validators-root",
        description="Reading genesis validators root",
        run="cat /data/genesis_validators_root.txt",
        files={"/data": genesis.files_artifacts[1]},
        wait=None,
        tolerations=shared_utils.get_tolerations(global_tolerations=global_tolerations),
        node_selectors=global_node_selectors,
    )
    osaka_time = ""
    osaka_time = plan.run_sh(
        name="read-osaka-time",
        description="Reading osaka time from genesis",
        run="jq '.config.osakaTime' /data/genesis.json | tr -d '\n'",
        files={"/data": genesis.files_artifacts[0]},
        tolerations=shared_utils.get_tolerations(global_tolerations=global_tolerations),
        node_selectors=global_node_selectors,
    )

    shadowfork_block_height = ""
    if latest_block != "":
        block_height_result = plan.run_sh(
            name="read-shadowfork-block-height",
            description="Reading shadowfork block height from latest_block.json",
            run="printf '%d' $(jq -r '.result.number' /shadowfork/latest_block.json | tr -d '\n')",
            files={"/shadowfork": latest_block},
            tolerations=tolerations,
            node_selectors=global_node_selectors,
        )
        shadowfork_block_height = block_height_result.output
        plan.print("Shadowfork block height: {0}".format(shadowfork_block_height))

    state_actor_data = None
    if use_state_actor:
        state_actor_data = state_actor.new_el_boot_data(
            plan,
            image,
            state_actor_output,
            state_actor_params,
            network_params,
            genesis.files_artifacts[0],
            el_types,
            tolerations,
            global_node_selectors,
        )

    result = el_cl_genesis_data.new_el_cl_genesis_data(
        genesis.files_artifacts[0],
        genesis_validators_root.output,
        osaka_time.output,
        shadowfork_block_height,
        state_actor_data,
    )

    return result


def new_env_file_for_el_cl_genesis_data(
    genesis_unix_timestamp,
    total_num_validator_keys_to_preregister,
    shadowfork_file,
    network_params,
    extra_env,
    el_genesis_block_file="",
):
    extra_env_safe = {}
    for k, v in extra_env.items():
        extra_env_safe[k] = json.encode(v)

    pq_enabled = network_params.pq_fork_epoch != constants.FAR_FUTURE_EPOCH

    return {
        "UnixTimestamp": genesis_unix_timestamp,
        "NetworkId": constants.NETWORK_ID[network_params.network.split("-")[0]]
        if shadowfork_file
        else network_params.network_id,  # This will override the network_id if shadowfork_file is present. If you want to use the network_id, please ensure that you don't use "shadowfork" in the network name.
        "DepositContractAddress": network_params.deposit_contract_address,
        "SlotDurationMs": network_params.slot_duration_ms,
        "PreregisteredValidatorKeysMnemonic": network_params.preregistered_validator_keys_mnemonic,
        "NumValidatorKeysToPreregister": total_num_validator_keys_to_preregister,
        "GenesisDelay": 0,  # This delay is already precaculated in the final_genesis_timestamp
        "GenesisGasLimit": network_params.genesis_gaslimit,
        "ShuffleValidators": "true"
        if network_params.shuffle_genesis_validators
        else "false",
        "MaxPerEpochActivationChurnLimit": network_params.max_per_epoch_activation_churn_limit,
        "ChurnLimitQuotient": network_params.churn_limit_quotient,
        "ConfirmationByzantineThreshold": network_params.confirmation_byzantine_threshold,
        "EjectionBalance": network_params.ejection_balance,
        "Eth1FollowDistance": network_params.eth1_follow_distance,
        "AltairForkEpoch": "{0}".format(network_params.altair_fork_epoch),
        "BellatrixForkEpoch": "{0}".format(network_params.bellatrix_fork_epoch),
        "CapellaForkEpoch": "{0}".format(network_params.capella_fork_epoch),
        "DenebForkEpoch": "{0}".format(network_params.deneb_fork_epoch),
        "ElectraForkEpoch": "{0}".format(network_params.electra_fork_epoch),
        "FuluForkEpoch": "{0}".format(network_params.fulu_fork_epoch),
        "GloasForkEpoch": "{0}".format(network_params.gloas_fork_epoch),
        "HezeForkEpoch": "{0}".format(network_params.heze_fork_epoch),
        "PQForkEpoch": "{0}".format(network_params.pq_fork_epoch),
        "XMSSPubkeyURL": network_params.xmss_pubkey_url,
        "XMSSLeaves": constants.DEFAULT_XMSS_LEAVES,
        "VRFSlots": constants.DEFAULT_VRF_SLOTS,
        "AttestationSubnetCountPQ": network_params.attestation_subnet_count_pq,
        "FramesEnabled": "true" if network_params.frames_enabled else "false",
        "GenesisForkVersion": constants.GENESIS_FORK_VERSION,
        "AltairForkVersion": constants.ALTAIR_FORK_VERSION,
        "BellatrixForkVersion": constants.BELLATRIX_FORK_VERSION,
        "CapellaForkVersion": constants.CAPELLA_FORK_VERSION,
        "DenebForkVersion": constants.DENEB_FORK_VERSION,
        "ElectraForkVersion": constants.ELECTRA_FORK_VERSION,
        "FuluForkVersion": constants.FULU_FORK_VERSION,
        "GloasForkVersion": constants.GLOAS_FORK_VERSION,
        "HezeForkVersion": constants.HEZE_FORK_VERSION,
        "PQForkVersion": constants.PQ_FORK_VERSION,
        "ShadowForkFile": shadowfork_file or el_genesis_block_file,
        "AdditionalValidatorMnemonics": get_additional_mnemonics_json(network_params),
        "MinValidatorWithdrawabilityDelay": network_params.min_validator_withdrawability_delay,
        "MinBuilderWithdrawabilityDelay": network_params.min_builder_withdrawability_delay,
        "DeployEip7002Contracts": "stub" if pq_enabled else "true",
        "DeployEip7251Contracts": "stub" if pq_enabled else "true",
        "DeployEip8282Contracts": "stub"
        if pq_enabled
        else network_params.deploy_eip8282_contracts,
        "DeployEip8483Contracts": network_params.deploy_eip8483_contracts
        and network_params.heze_fork_epoch != constants.FAR_FUTURE_EPOCH
        and not network_params.frames_enabled,
        "ShardCommitteePeriod": network_params.shard_committee_period,
        "AttestationDueBpsGloas": network_params.attestation_due_bps_gloas,
        "AggregateDueBpsGloas": network_params.aggregate_due_bps_gloas,
        "AggregationCutoffBps": network_params.aggregation_cutoff_bps,
        "AggregateDueBpsPq": network_params.aggregate_due_bps_pq,
        "AggregatorDelayBps": network_params.aggregator_delay_bps,
        "XCommitteeCounts": ",".join(
            [str(count) for count in network_params.x_committee_counts]
        ),
        "SyncMessageDueBpsGloas": network_params.sync_message_due_bps_gloas,
        "ContributionDueBpsGloas": network_params.contribution_due_bps_gloas,
        "PayloadDueBps": network_params.payload_due_bps,
        "PayloadAttestationDueBps": network_params.payload_attestation_due_bps,
        "SamplesPerSlot": network_params.samples_per_slot,
        "CustodyRequirement": network_params.custody_requirement,
        "MaxBlobsPerBlockElectra": network_params.max_blobs_per_block_electra,
        "TargetBlobsPerBlockElectra": network_params.target_blobs_per_block_electra,
        "MaxRequestBlocksDeneb": network_params.max_request_blocks_deneb,
        "BaseFeeUpdateFractionElectra": network_params.base_fee_update_fraction_electra,
        "Preset": network_params.preset,
        "AdditionalPreloadedContractsFile": GENESIS_VALUES_PATH
        + "/"
        + GENESIS_CONTRACTS_FILENAME,
        "PrefundedAccounts": json.encode(network_params.prefunded_accounts),
        "MaxPayloadSize": network_params.max_payload_size,
        "Bpo1Epoch": "{0}".format(network_params.bpo_1_epoch),
        "Bpo1MaxBlobs": network_params.bpo_1_max_blobs,
        "Bpo1TargetBlobs": network_params.bpo_1_target_blobs,
        "Bpo1BaseFeeUpdateFraction": network_params.bpo_1_base_fee_update_fraction,
        "Bpo2Epoch": "{0}".format(network_params.bpo_2_epoch),
        "Bpo2MaxBlobs": network_params.bpo_2_max_blobs,
        "Bpo2TargetBlobs": network_params.bpo_2_target_blobs,
        "Bpo2BaseFeeUpdateFraction": network_params.bpo_2_base_fee_update_fraction,
        "Bpo3Epoch": "{0}".format(network_params.bpo_3_epoch),
        "Bpo3MaxBlobs": network_params.bpo_3_max_blobs,
        "Bpo3TargetBlobs": network_params.bpo_3_target_blobs,
        "Bpo3BaseFeeUpdateFraction": network_params.bpo_3_base_fee_update_fraction,
        "Bpo4Epoch": "{0}".format(network_params.bpo_4_epoch),
        "Bpo4MaxBlobs": network_params.bpo_4_max_blobs,
        "Bpo4TargetBlobs": network_params.bpo_4_target_blobs,
        "Bpo4BaseFeeUpdateFraction": network_params.bpo_4_base_fee_update_fraction,
        "Bpo5Epoch": "{0}".format(network_params.bpo_5_epoch),
        "Bpo5MaxBlobs": network_params.bpo_5_max_blobs,
        "Bpo5TargetBlobs": network_params.bpo_5_target_blobs,
        "Bpo5BaseFeeUpdateFraction": network_params.bpo_5_base_fee_update_fraction,
        "GasLimitSchedule": json.encode(network_params.gas_limit_schedule),
        "WithdrawalType": "{0}".format(network_params.withdrawal_type),
        "WithdrawalAddress": network_params.withdrawal_address,
        "ValidatorBalance": int(network_params.validator_balance * 1000000000),
        "BuilderCount": network_params.builder_count,
        "BuilderBalance": int(network_params.builder_balance * 1000000000)
        if network_params.builder_balance > 0
        else 0,
        "MinEpochsForDataColumnSidecarsRequests": network_params.min_epochs_for_data_column_sidecars_requests,
        "ExtraEnvVars": extra_env_safe,
    }


def new_additionsl_contracts_file_for_el_cl_genesis_data(
    network_params,
):
    additional_contracts_json = network_params.additional_preloaded_contracts
    if type(additional_contracts_json) != "string":
        additional_contracts_json = json.encode(additional_contracts_json)

    return {
        "AdditionalPreloadedContracts": additional_contracts_json,
    }


def get_additional_mnemonics_json(
    network_params,
):
    additional_mnemonics_json = network_params.additional_mnemonics
    if type(additional_mnemonics_json) == "string":
        # re-encode json to trim whitespaces and newlines
        additional_mnemonics_json = json.decode(additional_mnemonics_json)

    additional_mnemonics_json = json.encode(json.encode(additional_mnemonics_json))

    return additional_mnemonics_json
