def exit_status(powerline, segment_info):
    """Display the most recent command exit code.

    Highlight groups used: ``exit_success``, ``exit_fail``.
    """
    status = segment_info["args"].last_exit_code
    status = 0 if status is None else int(status)
    return [{
        "contents": str(status),
        "highlight_groups": ["exit_success" if status == 0 else "exit_fail"],
    }]
