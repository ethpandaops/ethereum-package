shared_utils = import_module("../../shared_utils/shared_utils.star")
constants = import_module("../../package_io/constants.star")
keystore_files_module = import_module("./keystore_files.star")
keystores_result = import_module("./generate_keystores_result.star")

NODE_KEYSTORES_OUTPUT_DIRPATH_FORMAT_STR = "/node-{0}-keystores{1}/"

# Prysm keystores are encrypted with a password
PRYSM_PASSWORD = "password"
PRYSM_PASSWORD_FILEPATH_ON_GENERATOR = "/tmp/prysm-password.txt"

KEYSTORES_GENERATION_TOOL_NAME = "/app/eth2-val-tools"

ETH_VAL_TOOLS_IMAGE = "ethpandaops/eth2-val-tools:latest"
# Writes the keystores and key caches of ERC-8519 version 5 (ethpandaops/eth2-val-tools#9)
ETH_VAL_TOOLS_IZAR_IMAGE = "ghcr.io/ethpandaops/eth2-val-tools:erc8519-6bea29a"

SUCCESSFUL_EXEC_CMD_EXIT_CODE = 0

RAW_KEYS_DIRNAME = "keys"
RAW_SECRETS_DIRNAME = "secrets"

NIMBUS_KEYS_DIRNAME = "nimbus-keys"
PRYSM_DIRNAME = "prysm"

TEKU_KEYS_DIRNAME = "teku-keys"
TEKU_SECRETS_DIRNAME = "teku-secrets"

PQ_KEYS_DIRNAME = "pq-keys"
PUBLISHED_PQ_KEYS_DIRPATH = "/published-pq-keys"
PQ_REGISTRATIONS_ARTIFACT_NAME = "pq-registrations"
# In ETH, the maximum effective balance that the registrations ask for
PQ_REGISTRATION_SWEEP_THRESHOLD = 2048

KEYSTORE_GENERATION_FINISHED_FILEPATH_FORMAT = "/tmp/keystores_generated-{0}-{1}"

SERVICE_NAME_PREFIX = "validator-key-generation-"

ENTRYPOINT_ARGS = [
    "sleep",
    "99999",
]


def keystore_artifact_basename(
    padded_idx, participant, keystore_start_index, keystore_end_index_inclusive
):
    if participant.el_type == constants.EL_TYPE.none:
        return "{0}-{1}-{2}-{3}".format(
            padded_idx,
            participant.cl_type,
            keystore_start_index,
            keystore_end_index_inclusive,
        )
    return "{0}-{1}-{2}-{3}-{4}".format(
        padded_idx,
        participant.cl_type,
        participant.el_type,
        keystore_start_index,
        keystore_end_index_inclusive,
    )


# Launches a prelaunch data generator IMAGE, for use in various of the genesis generation
def launch_prelaunch_data_generator(
    plan,
    files_artifact_mountpoints,
    service_name_suffix,
    docker_cache_params,
    image,
):
    config = get_config(files_artifact_mountpoints, docker_cache_params, image)

    service_name = "{0}{1}".format(
        SERVICE_NAME_PREFIX,
        service_name_suffix,
    )
    plan.add_service(service_name, config)

    return service_name


def launch_prelaunch_data_generator_parallel(
    plan, files_artifact_mountpoints, service_name_suffixes, docker_cache_params, image
):
    config = get_config(files_artifact_mountpoints, docker_cache_params, image)
    service_names = [
        "{0}{1}".format(
            SERVICE_NAME_PREFIX,
            service_name_suffix,
        )
        for service_name_suffix in service_name_suffixes
    ]
    services_to_add = {service_name: config for service_name in service_names}
    plan.add_services(services_to_add)
    return service_names


def get_config(files_artifact_mountpoints, docker_cache_params, image):
    return ServiceConfig(
        image=shared_utils.docker_cache_image_calc(
            docker_cache_params,
            image,
        ),
        entrypoint=ENTRYPOINT_ARGS,
        files=files_artifact_mountpoints,
    )


# Generates keystores for the given number of nodes from the given mnemonic, where each keystore contains approximately
#
# 	num_keys / num_nodes keys
def pq_keystores_cmd(mnemonic, pq_keys, output_dirpath, start_index, stop_index):
    pq_dirpath = output_dirpath + PQ_KEYS_DIRNAME
    generate_cmd = '{0} pq-keys --mnemonic "{1}" --chain-id {2} --source-min {3} --source-max {4} --xmss-leaves {5} --vrf-slots {6} --devnet-pruning --out-loc {7}'.format(
        KEYSTORES_GENERATION_TOOL_NAME,
        mnemonic,
        pq_keys.chain_id,
        start_index,
        stop_index,
        pq_keys.xmss_leaves,
        pq_keys.vrf_slots,
        pq_dirpath,
    )
    # An ERC-8519 cache is named after its keystore: .json, .xmsscache and .vrfcache
    layouts_cmd = "cd {0} && mkdir -p {1} {2} {3} && for dir in {4}/0x*; do key=${{dir##*/}}; mkdir -p {3}/$key; for file in $dir/voting-keystore.*; do cp $file {1}/$key.${{file##*.}}; cp $file {3}/$key/keystore.${{file##*.}}; done; cp {5}/$key {2}/$key.txt; done && chmod 0777 -R {1}".format(
        pq_dirpath,
        TEKU_KEYS_DIRNAME,
        TEKU_SECRETS_DIRNAME,
        NIMBUS_KEYS_DIRNAME,
        RAW_KEYS_DIRNAME,
        RAW_SECRETS_DIRNAME,
    )
    cmds = [generate_cmd, layouts_cmd]
    if pq_keys.xmss_cache_url != "":
        # pq-keys builds no key that is in its output directory already, so with the
        # published records in place it only writes the keystores
        cmds.insert(
            0,
            "mkdir -p {0} && cp {1}/*.json {0}/ && for file in {1}/*.bin {1}/*.xmss {1}/*.vrf; do dd if=$file of={0}/$(basename $file) bs=$(($(stat -c %s $file) / {2})) skip={3} seek={3} count={4} conv=notrunc status=none || exit 1; done".format(
                pq_dirpath,
                PUBLISHED_PQ_KEYS_DIRPATH,
                pq_keys.validator_count,
                start_index,
                stop_index - start_index,
            ),
        )
    return " && ".join(cmds)


# Downloads the published key files next to xmss_cache_url, as far as the validators of
# the network go. Every file has one record of a fixed size per validator.
def fetch_published_pq_keys(plan, pq_keys):
    if pq_keys == None or pq_keys.xmss_cache_url == "":
        return {}
    base_url = pq_keys.xmss_cache_url.removesuffix(".xmss")
    result = plan.run_sh(
        name="fetch-pq-keys",
        description="Downloading the published PQ keys of {0} validators".format(
            pq_keys.validator_count
        ),
        run="""set -eu
mkdir -p /keys && cd /keys
size() {{ curl -fsSIL --retry 5 "$1" | tr -d '\r' | awk 'tolower($1) == "content-length:" {{ size = $2 }} END {{ print size }}'; }}
curl -fsSL --retry 5 -O {0}.json
keys=$(($(size {0}.bin) / 80))
[ $keys -ge {2} ] || {{ echo "{0} has $keys keys, the network has {2} validators"; exit 1; }}
for ext in bin xmss vrf; do
  bytes=$(($(size {0}.$ext) / keys * {2}))
  curl -fsSL --retry 5 -r 0-$((bytes - 1)) -O {0}.$ext
  [ $(stat -c %s {1}.$ext) -eq $bytes ] || {{ echo "{0}.$ext: the server ignored the range"; exit 1; }}
done""".format(
            base_url, base_url.split("/")[-1], pq_keys.validator_count
        ),
        store=[StoreSpec(src="/keys/*", name="published-pq-keys")],
        wait="30m",
    )
    return {PUBLISHED_PQ_KEYS_DIRPATH: result.files_artifacts[0]}


# Signs the EIP-8483 registration of every validator of the network, for the assertoor
# test that sends them: one JSON object per line, in the order of the validator indices
def generate_pq_registrations(
    plan, mnemonic, participants, per_node_keystores, pq_keys
):
    files = {}
    cmds = ["mkdir -p /registrations"]
    start_index = 0
    for idx, participant in enumerate(participants):
        if participant.validator_count == 0:
            continue
        keystores = per_node_keystores[idx]
        mountpoint = "/keystores-{0}".format(idx)
        files[mountpoint] = keystores.files_artifact_uuid
        stop_index = start_index + participant.validator_count
        cmds.append(
            '{0} pq-registration --mnemonic "{1}" --chain-id {2} --source-min {3} --source-max {4} --keys-loc {5}/{6} --devnet-pruning --sweep-threshold {7} >> /registrations/registrations.jsonl'.format(
                KEYSTORES_GENERATION_TOOL_NAME,
                mnemonic,
                pq_keys.chain_id,
                start_index,
                stop_index,
                mountpoint,
                keystores.pq_keys_relative_dirpath,
                PQ_REGISTRATION_SWEEP_THRESHOLD,
            )
        )
        start_index = stop_index
    plan.run_sh(
        name="generate-pq-registrations",
        description="Signing the post-quantum registrations of the validators",
        run=" && ".join(cmds),
        image=ETH_VAL_TOOLS_IZAR_IMAGE,
        files=files,
        store=[StoreSpec(src="/registrations", name=PQ_REGISTRATIONS_ARTIFACT_NAME)],
        wait="10m",
    )


def new_node_keystore_files(artifact_name, base_dirname_in_artifact, pq_keys):
    keys_dirname = base_dirname_in_artifact
    if pq_keys != None:
        keys_dirname = shared_utils.path_join(base_dirname_in_artifact, PQ_KEYS_DIRNAME)
    return keystore_files_module.new_keystore_files(
        artifact_name,
        shared_utils.path_join(base_dirname_in_artifact),
        shared_utils.path_join(keys_dirname, RAW_KEYS_DIRNAME),
        shared_utils.path_join(keys_dirname, RAW_SECRETS_DIRNAME),
        shared_utils.path_join(keys_dirname, NIMBUS_KEYS_DIRNAME),
        shared_utils.path_join(base_dirname_in_artifact, PRYSM_DIRNAME),
        shared_utils.path_join(keys_dirname, TEKU_KEYS_DIRNAME),
        shared_utils.path_join(keys_dirname, TEKU_SECRETS_DIRNAME),
        keys_dirname if pq_keys != None else None,
    )


def generate_validator_keystores(
    plan, mnemonic, participants, docker_cache_params, pq_keys=None
):
    service_name = launch_prelaunch_data_generator(
        plan,
        fetch_published_pq_keys(plan, pq_keys),
        "cl-validator-keystore",
        docker_cache_params,
        ETH_VAL_TOOLS_IMAGE if pq_keys == None else ETH_VAL_TOOLS_IZAR_IMAGE,
    )

    all_output_dirpaths = []
    all_sub_command_strs = []
    running_total_validator_count = 0

    for idx, participant in enumerate(participants):
        output_dirpath = NODE_KEYSTORES_OUTPUT_DIRPATH_FORMAT_STR.format(idx, "")
        if participant.validator_count == 0:
            all_output_dirpaths.append(output_dirpath)
            continue

        start_index = running_total_validator_count
        stop_index = start_index + participant.validator_count

        generate_keystores_cmd = '{0} keystores --insecure --prysm-pass {1} --out-loc {2} --source-mnemonic "{3}" --source-min {4} --source-max {5}'.format(
            KEYSTORES_GENERATION_TOOL_NAME,
            PRYSM_PASSWORD,
            output_dirpath,
            mnemonic,
            start_index,
            stop_index,
        )
        all_output_dirpaths.append(output_dirpath)
        all_sub_command_strs.append(generate_keystores_cmd)
        if pq_keys != None:
            all_sub_command_strs.append(
                pq_keystores_cmd(
                    mnemonic, pq_keys, output_dirpath, start_index, stop_index
                )
            )

        teku_permissions_cmd = "chmod 0777 -R " + output_dirpath + TEKU_KEYS_DIRNAME
        raw_secret_permissions_cmd = (
            "chmod 0600 -R " + output_dirpath + RAW_SECRETS_DIRNAME
        )
        all_sub_command_strs.append(teku_permissions_cmd)
        all_sub_command_strs.append(raw_secret_permissions_cmd)

        running_total_validator_count += participant.validator_count

    command_str = " && ".join(all_sub_command_strs)

    command_result = plan.exec(
        service_name=service_name,
        description="Generating keystores",
        recipe=ExecRecipe(command=["sh", "-c", command_str]),
    )
    plan.verify(command_result["code"], "==", SUCCESSFUL_EXEC_CMD_EXIT_CODE)

    # Store outputs into files artifacts
    keystore_files = []
    running_total_validator_count = 0
    for idx, participant in enumerate(participants):
        if participant.validator_count == 0:
            keystore_files.append(None)
            continue

        output_dirpath = NODE_KEYSTORES_OUTPUT_DIRPATH_FORMAT_STR.format(idx, "")
        padded_idx = shared_utils.zfill_custom(idx + 1, len(str(len(participants))))
        keystore_start_index = running_total_validator_count
        keystore_stop_index = (
            running_total_validator_count + participant.validator_count
        )

        artifact_name = keystore_artifact_basename(
            padded_idx,
            participant,
            keystore_start_index,
            keystore_stop_index - 1,
        )
        artifact_name = plan.store_service_files(
            service_name,
            output_dirpath,
            name=artifact_name,
            depends_on=command_result["output"],
        )

        base_dirname_in_artifact = shared_utils.path_base(output_dirpath)
        to_add = new_node_keystore_files(
            artifact_name, base_dirname_in_artifact, pq_keys
        )

        keystore_files.append(to_add)

        running_total_validator_count += participant.validator_count

    write_prysm_password_file_cmd = [
        "sh",
        "-c",
        "echo '{0}' > {1}".format(
            PRYSM_PASSWORD,
            PRYSM_PASSWORD_FILEPATH_ON_GENERATOR,
        ),
    ]
    write_prysm_password_file_cmd_result = plan.exec(
        service_name=service_name,
        description="Storing prysm password in a file",
        recipe=ExecRecipe(command=write_prysm_password_file_cmd),
    )
    plan.verify(
        write_prysm_password_file_cmd_result["code"],
        "==",
        SUCCESSFUL_EXEC_CMD_EXIT_CODE,
    )

    prysm_password_artifact_name = plan.store_service_files(
        service_name,
        PRYSM_PASSWORD_FILEPATH_ON_GENERATOR,
        name="prysm-password",
        depends_on=write_prysm_password_file_cmd_result["output"],
    )

    result = keystores_result.new_generate_keystores_result(
        prysm_password_artifact_name,
        shared_utils.path_base(PRYSM_PASSWORD_FILEPATH_ON_GENERATOR),
        keystore_files,
    )

    return result


# this is like above but runs things in parallel - for large networks that run on k8s or gigantic dockers
def generate_validator_keystores_in_parallel(
    plan, mnemonic, participants, docker_cache_params, pq_keys=None
):
    service_names = launch_prelaunch_data_generator_parallel(
        plan,
        fetch_published_pq_keys(plan, pq_keys),
        ["cl-validator-keystore-" + str(idx) for idx in range(0, len(participants))],
        docker_cache_params,
        ETH_VAL_TOOLS_IMAGE if pq_keys == None else ETH_VAL_TOOLS_IZAR_IMAGE,
    )
    all_output_dirpaths = []
    all_generation_commands = []
    finished_files_to_verify = []
    running_total_validator_count = 0
    for idx, participant in enumerate(participants):
        output_dirpath = NODE_KEYSTORES_OUTPUT_DIRPATH_FORMAT_STR.format(idx, "")
        if participant.validator_count == 0:
            all_generation_commands.append(None)
            all_output_dirpaths.append(None)
            finished_files_to_verify.append(None)
            continue
        start_index = running_total_validator_count
        running_total_validator_count += participant.validator_count
        stop_index = start_index + participant.validator_count
        generation_finished_filepath = (
            KEYSTORE_GENERATION_FINISHED_FILEPATH_FORMAT.format(start_index, stop_index)
        )
        finished_files_to_verify.append(generation_finished_filepath)

        generate_keystores_cmd = 'nohup {0} keystores --insecure --prysm-pass {1} --out-loc {2} --source-mnemonic "{3}" --source-min {4} --source-max {5}{6} && touch {7}'.format(
            KEYSTORES_GENERATION_TOOL_NAME,
            PRYSM_PASSWORD,
            output_dirpath,
            mnemonic,
            start_index,
            stop_index,
            ""
            if pq_keys == None
            else " && "
            + pq_keystores_cmd(
                mnemonic, pq_keys, output_dirpath, start_index, stop_index
            ),
            generation_finished_filepath,
        )
        teku_permissions_cmd = (
            " && chmod 777 -R " + output_dirpath + "/" + TEKU_KEYS_DIRNAME
        )
        raw_secret_permissions_cmd = (
            " && chmod 0600 -R " + output_dirpath + "/" + RAW_SECRETS_DIRNAME
        )
        generate_keystores_cmd += teku_permissions_cmd
        generate_keystores_cmd += raw_secret_permissions_cmd
        all_generation_commands.append(generate_keystores_cmd)
        all_output_dirpaths.append(output_dirpath)

    # spin up all jobs
    for idx in range(0, len(participants)):
        service_name = service_names[idx]
        generation_command = all_generation_commands[idx]
        if generation_command == None:
            # no generation command as validator count is 0
            continue
        plan.exec(
            service_name=service_name,
            description="Generating keystore for participant " + str(idx),
            recipe=ExecRecipe(
                command=["sh", "-c", generation_command + " >/dev/null 2>&1 &"]
            ),
        )

    # verify that files got created
    for idx in range(0, len(participants)):
        service_name = service_names[idx]
        output_dirpath = all_output_dirpaths[idx]
        if output_dirpath == None:
            # no output dir path as validator count is 0
            continue
        generation_finished_filepath = finished_files_to_verify[idx]
        verification_command = ["ls", generation_finished_filepath]
        plan.wait(
            recipe=ExecRecipe(command=verification_command),
            service_name=service_name,
            field="code",
            assertion="==",
            target_value=0,
            timeout="5m",
            interval="0.5s",
        )

    # Store outputs into files artifacts
    keystore_files = []
    running_total_validator_count = 0
    for idx, participant in enumerate(participants):
        output_dirpath = all_output_dirpaths[idx]
        if participant.validator_count == 0:
            keystore_files.append(None)
            continue
        service_name = service_names[idx]

        padded_idx = shared_utils.zfill_custom(idx + 1, len(str(len(participants))))
        keystore_start_index = running_total_validator_count
        running_total_validator_count += participant.validator_count
        keystore_stop_index = (keystore_start_index + participant.validator_count) - 1
        artifact_name = keystore_artifact_basename(
            padded_idx,
            participant,
            keystore_start_index,
            keystore_stop_index,
        )
        artifact_name = plan.store_service_files(
            service_name, output_dirpath, name=artifact_name
        )

        # This is necessary because the way Kurtosis currently implements artifact-storing is
        base_dirname_in_artifact = shared_utils.path_base(output_dirpath)
        to_add = new_node_keystore_files(
            artifact_name, base_dirname_in_artifact, pq_keys
        )

        keystore_files.append(to_add)

    write_prysm_password_file_cmd = [
        "sh",
        "-c",
        "echo '{0}' > {1}".format(
            PRYSM_PASSWORD,
            PRYSM_PASSWORD_FILEPATH_ON_GENERATOR,
        ),
    ]
    write_prysm_password_file_cmd_result = plan.exec(
        service_name=service_names[0],
        description="Storing prysm password in a file",
        recipe=ExecRecipe(command=write_prysm_password_file_cmd),
    )
    plan.verify(
        write_prysm_password_file_cmd_result["code"],
        "==",
        SUCCESSFUL_EXEC_CMD_EXIT_CODE,
    )

    prysm_password_artifact_name = plan.store_service_files(
        service_names[0], PRYSM_PASSWORD_FILEPATH_ON_GENERATOR, name="prysm-password"
    )

    result = keystores_result.new_generate_keystores_result(
        prysm_password_artifact_name,
        shared_utils.path_base(PRYSM_PASSWORD_FILEPATH_ON_GENERATOR),
        keystore_files,
    )

    # we don't cleanup the containers as its a costly operation
    return result
