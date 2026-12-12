load("render.star", "render")
load("encoding/base64.star", "base64")
load("./client.star", "client")

PLEX = "#E5A00D"
GREY = "#8A8A8A"
FRAMES_PER_SESSION = 60  # ~6s each at 100ms per frame

def poster(data):
    if data:
        return render.Image(src = base64.decode(data), width = 22, height = 32)

    # Placeholder: Plex-orange chevron on a dark tile.
    return render.Box(
        width = 22,
        height = 32,
        color = "#1F1F1F",
        child = render.Text(content = ">", font = "6x13", color = PLEX),
    )

def progress_bar(fraction, width):
    filled = int(width * fraction)
    if filled < 0:
        filled = 0
    if filled > width:
        filled = width
    return render.Stack(children = [
        render.Box(width = width, height = 2, color = "#333333"),
        render.Box(width = max(filled, 1), height = 2, color = PLEX),
    ])

def session_view(session):
    text_width = 64 - 22 - 2
    state_icon = "||" if session.get("state") == "paused" else ">"
    return render.Row(
        children = [
            poster(session.get("poster")),
            render.Padding(
                pad = (2, 1, 0, 0),
                child = render.Column(
                    main_align = "space_between",
                    expanded = True,
                    children = [
                        render.Marquee(
                            offset_start = 0,
                            width = text_width,
                            child = render.Text(content = session.get("title", ""), font = "tb-8"),
                        ),
                        render.Marquee(
                            offset_start = 0,
                            width = text_width,
                            child = render.Text(content = session.get("subtitle", ""), font = "tom-thumb", color = GREY),
                        ),
                        render.Row(children = [
                            render.Text(content = state_icon + " ", font = "tom-thumb", color = PLEX),
                            render.Marquee(
                            offset_start = 0,
                                width = text_width - 8,
                                child = render.Text(content = session.get("user", ""), font = "tom-thumb", color = PLEX),
                            ),
                        ]),
                        render.Padding(pad = (0, 0, 0, 1), child = progress_bar(float(session.get("progress", 0)), text_width - 1)),
                    ],
                ),
            ),
        ],
    )

def main(config):
    result = client.get_sessions(
        config.get("base_url"),
        config.get("token"),
        config.get("demo"),
    )
    sessions = result.get("sessions", [])

    # Nothing playing (or Plex unreachable): render nothing, so Pixbyt removes the screen.
    if not sessions:
        return []

    if len(sessions) == 1:
        return render.Root(delay = 100, child = session_view(sessions[0]))

    # Sequence gives each stream its own clock, so its text scrolls from the start.
    return render.Root(delay = 100, child = render.Sequence(children = [
        render.Animation(children = [session_view(session)] * FRAMES_PER_SESSION)
        for session in sessions
    ]))
