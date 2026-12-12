load("pixlib/file.star", "file")

def client.get_sessions(base_url, token, demo):
    input = {"base_url": base_url, "token": token, "demo": demo}
    output = file.exec("plex.py", input)

    # Posters are base64 blobs: log only the summary.
    print("---plex.py--> %d session(s) %s" % (len(output.get("sessions", [])), output.get("error", "")))

    return output
