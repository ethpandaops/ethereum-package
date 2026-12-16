def new_el_cl_genesis_data(
    files_artifact_uuid,
    genesis_validators_root,
    osaka_time="",
    shadowfork_block_height="",
    state_actor=None,
):
    return struct(
        files_artifact_uuid=files_artifact_uuid,
        genesis_validators_root=genesis_validators_root,
        osaka_time=osaka_time,
        shadowfork_block_height=shadowfork_block_height,
        # state_actor.new_el_boot_data() when the EL databases come from state-actor
        state_actor=state_actor,
    )
