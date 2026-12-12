load("render.star", "render")
load("./client.star", "client")

GREEN = "#3CDB4E"
DIM = "#1F7A2A"
BODY = "#D8D8D8"
GLASS = "#4FA3E0"

def ago(minutes):
    if minutes < 1:
        return "just now"
    if minutes < 60:
        return "%dm ago" % minutes
    return "%dh%02dm ago" % (minutes // 60, minutes % 60)

def washer_icon(size):
    door = size - 6
    return render.Box(
        width = size,
        height = size,
        color = BODY,
        child = render.Padding(
            pad = (1, 2, 1, 1),
            child = render.Column(
                cross_align = "center",
                children = [
                    render.Box(width = size - 2, height = 1, color = "#888888"),
                    render.Box(
                        width = size - 2,
                        height = size - 4,
                        child = render.Circle(diameter = door, color = GLASS),
                    ),
                ],
            ),
        ),
    )

def blink(text, font):
    return render.Animation(children = [
        render.Text(content = text, font = font, color = GREEN),
        render.Text(content = text, font = font, color = DIM),
    ])

def single(label, minutes):
    return render.Row(
        expanded = True,
        main_align = "space_evenly",
        cross_align = "center",
        children = [
            washer_icon(20),
            render.Column(
                cross_align = "start",
                children = [
                    render.Text(content = label, font = "tb-8"),
                    blink("DONE!", "6x13"),
                    render.Text(content = ago(minutes), font = "tom-thumb", color = "#AAAAAA"),
                ],
            ),
        ],
    )

def row(label, minutes):
    return render.Row(
        expanded = True,
        main_align = "start",
        cross_align = "center",
        children = [
            render.Padding(pad = (1, 0, 3, 0), child = washer_icon(12)),
            render.Column(children = [
                blink(label + " DONE", "tom-thumb"),
                render.Text(content = ago(minutes), font = "tom-thumb", color = "#AAAAAA"),
            ]),
        ],
    )

def main(config):
    status = client.get_status(
        config.get("base_url"),
        config.get("token"),
        config.get("window_minutes"),
        config.get("force"),
    )

    done = []
    for name, label in [("washer", "WASHER"), ("dryer", "DRYER")]:
        machine = status.get(name) or {}
        if machine.get("done"):
            done.append((label, int(machine.get("minutes_ago", 0))))

    # Nothing finished recently: render nothing, so Pixbyt removes the screen.
    if not done:
        return []

    if len(done) == 1:
        child = single(done[0][0], done[0][1])
    else:
        child = render.Column(
            expanded = True,
            main_align = "space_around",
            children = [row(label, minutes) for label, minutes in done],
        )

    return render.Root(delay = 600, child = child)
