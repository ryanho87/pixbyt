load("pixlib/file.star", "file")

def client.get_status(base_url, token, window_minutes, force):
    input = {
        "base_url": base_url,
        "token": token,
        "window_minutes": window_minutes,
        "force": force,
    }
    output = file.exec("laundry.py", input)

    print("---laundry.py--> %s" % (output))

    return output
