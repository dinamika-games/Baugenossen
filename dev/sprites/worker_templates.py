"""The templates of the worker's helmet and vest: the player in the push-up position as the
camera sees them (mirrored, as the player sees themselves), in four views.

Each view is a grey placeholder player on magenta with black dots on the COCO key points which
the pose model (RTMPose) gives. write_worker_prompt.py draws them for ChatGPT; cut_worker.py
finds the dots in the paintings to align them, and writes the key points for the game.
"""

SIZE = 1024

MAGENTA = "#ff00ff"
HEAD = "#aaaaaa"
EAR = "#969696"
TORSO = "#bdbdbd"
ARM = "#b0b0b0"
LEG = "#c4c4c4"
HAND = "#a4a4a4"
FEATURE = "#707070"
EYE = "#262626"
DOT = "#000000"

# The key points which the camera does not see in a view (behind the head): no dot, and marked
# as not visible in anchors.json (their coordinates are estimates).
HIDDEN = {
    "front_low": {"left_hip", "right_hip"},
    "bottom": {"left_hip", "right_hip"},
    "three_quarter": {"right_ear"},
}

HELMET = "#f2c230"
HELMET_DARK = "#c99a1a"
VEST = "#ff7a1a"
STRIPE = "#e8eef2"

# The key points of RTMPose (COCO order) used here; the others are not seen.
NAMES = [
    "nose",
    "left_eye",
    "right_eye",
    "left_ear",
    "right_ear",
    "left_shoulder",
    "right_shoulder",
    "left_elbow",
    "right_elbow",
    "left_wrist",
    "right_wrist",
    "left_hip",
    "right_hip",
]


def el(cx, cy, rx, ry, fill, rot=0.0):
    return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="{fill}" transform="rotate({rot} {cx} {cy})"/>'


def poly(points, fill, stroke=None, sw=0):
    pts = " ".join(f"{x},{y}" for x, y in points)
    s = f' stroke="{stroke}" stroke-width="{sw}" stroke-linejoin="round"' if stroke else ""
    return f'<polygon points="{pts}" fill="{fill}"{s}/>'


def limb(points, width, fill):
    d = "M" + " L".join(f"{x},{y}" for x, y in points)
    return f'<path d="{d}" fill="none" stroke="{fill}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>'


def path(d, fill, stroke=None, sw=0):
    s = (
        f' stroke="{stroke}" stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round"'
        if stroke
        else ""
    )
    return f'<path d="{d}" fill="{fill}"{s}/>'


def mid(a, b, t=0.5):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


# --- the views ---------------------------------------------------------------------------------
# Each view: the key points (in the mirrored picture: the player's left shoulder is on the
# LEFT of the picture, as in a mirror), drawing functions of the body, the helmet and the vest.
# "left"/"right" are the player's own sides.


def view_front_low():
    k = {
        "nose": (512, 532),
        "left_eye": (468, 492),
        "right_eye": (556, 492),
        "left_ear": (400, 478),
        "right_ear": (624, 478),
        "left_shoulder": (300, 540),
        "right_shoulder": (724, 540),
        "left_elbow": (306, 720),
        "right_elbow": (718, 720),
        "left_wrist": (318, 890),
        "right_wrist": (706, 890),
        "left_hip": (450, 400),
        "right_hip": (574, 400),
    }
    back = [(250, 560), (450, 392), (574, 392), (774, 560)]

    def body():
        return [
            poly(back, TORSO),
            limb([k["left_shoulder"], k["left_elbow"], k["left_wrist"]], 92, ARM),
            limb([k["right_shoulder"], k["right_elbow"], k["right_wrist"]], 92, ARM),
            el(300, 545, 75, 55, TORSO),
            el(724, 545, 75, 55, TORSO),
            el(312, 905, 62, 26, HAND),
            el(712, 905, 62, 26, HAND),
            el(400, 480, 22, 44, EAR),
            el(624, 480, 22, 44, EAR),
            el(512, 470, 110, 128, HEAD),
            el(468, 492, 26, 14, EYE),
            el(556, 492, 26, 14, EYE),
            limb([(512, 505), (512, 545)], 5, FEATURE),
            path("M478,575 Q512,595 546,575", "none", FEATURE, 5),
        ]

    def helmet():
        return [
            path("M394,430 C394,300 630,300 630,430 Z", HELMET, "#3b2a1c", 5),
            limb([(512, 330), (512, 428)], 26, HELMET_DARK),
            el(512, 436, 146, 26, HELMET),
        ]

    def vest():
        return [
            poly(
                [
                    (236, 575),
                    (300, 480),
                    (450, 392),
                    (574, 392),
                    (724, 480),
                    (788, 575),
                    (680, 560),
                    (512, 452),
                    (344, 560),
                ],
                VEST,
            ),
            poly(
                [
                    (300, 505),
                    (420, 430),
                    (604, 430),
                    (724, 505),
                    (700, 520),
                    (512, 470),
                    (324, 520),
                ],
                STRIPE,
            ),
        ]

    return (
        "front_low",
        "Camera on the floor in front of the player (about 2 m away, 20–40 cm high). The player is at the top of a push-up (straight arms), head towards the camera, looking down and a little forward. We see the face from above the eyes, the top of the head, both shoulders and straight arms going down to the hands on the floor, and a sliver of the upper back rising behind the head.",
        k,
        body,
        helmet,
        vest,
    )


def view_front_high():
    k = {
        "nose": (512, 690),
        "left_eye": (470, 668),
        "right_eye": (554, 668),
        "left_ear": (408, 612),
        "right_ear": (616, 612),
        "left_shoulder": (300, 580),
        "right_shoulder": (724, 580),
        "left_elbow": (282, 740),
        "right_elbow": (742, 740),
        "left_wrist": (300, 900),
        "right_wrist": (724, 900),
        "left_hip": (408, 250),
        "right_hip": (616, 250),
    }

    def body():
        return [
            limb([(440, 250), (470, 40)], 110, LEG),
            limb([(584, 250), (554, 40)], 110, LEG),
            poly([(250, 600), (380, 230), (644, 230), (774, 600)], TORSO),
            limb([k["left_shoulder"], k["left_elbow"], k["left_wrist"]], 92, ARM),
            limb([k["right_shoulder"], k["right_elbow"], k["right_wrist"]], 92, ARM),
            el(300, 585, 78, 58, TORSO),
            el(724, 585, 78, 58, TORSO),
            el(300, 912, 60, 26, HAND),
            el(724, 912, 60, 26, HAND),
            el(408, 615, 20, 40, EAR),
            el(616, 615, 20, 40, EAR),
            el(512, 610, 112, 118, HEAD),
            el(470, 668, 22, 9, EYE),
            el(554, 668, 22, 9, EYE),
            limb([(512, 680), (512, 700)], 5, FEATURE),
        ]

    def helmet():
        return [
            el(512, 600, 124, 118, HELMET),
            path("M392,600 A124,118 0 0 1 632,600", "none", "#3b2a1c", 5),
            limb([(512, 488), (512, 712)], 30, HELMET_DARK),
            path("M388,640 Q512,700 636,640", "none", HELMET_DARK, 18),
        ]

    def vest():
        return [
            poly(
                [
                    (240, 610),
                    (300, 525),
                    (390, 255),
                    (634, 255),
                    (724, 525),
                    (784, 610),
                    (700, 600),
                    (512, 520),
                    (324, 600),
                ],
                VEST,
            ),
            poly([(330, 450), (694, 450), (680, 490), (344, 490)], STRIPE),
            poly([(368, 330), (656, 330), (646, 365), (378, 365)], STRIPE),
        ]

    return (
        "front_high",
        "Camera on a table or chair in front of the player (about 2 m away, about 1 m high), looking down at about 35°. The player is at the top of a push-up, head towards the camera, looking at the floor. We see the top of the head (the crown), barely the eyes, both shoulders, the arms going down to the hands, and the whole back rising up the picture to the hips, the legs beyond.",
        k,
        body,
        helmet,
        vest,
    )


def view_three_quarter():
    k = {
        "nose": (226, 548),
        "left_eye": (292, 512),
        "right_eye": (240, 516),
        "left_ear": (372, 500),
        "right_ear": (214, 470),
        "left_shoulder": (440, 560),
        "right_shoulder": (330, 548),
        "left_elbow": (448, 720),
        "right_elbow": (342, 712),
        "left_wrist": (452, 880),
        "right_wrist": (348, 868),
        "left_hip": (800, 470),
        "right_hip": (740, 452),
    }

    def body():
        return [
            limb([(790, 470), (1020, 560)], 100, LEG),
            limb([k["right_shoulder"], k["right_elbow"], k["right_wrist"]], 84, "#9c9c9c"),
            poly([(300, 600), (360, 500), (780, 420), (860, 500), (470, 620)], TORSO),
            limb([k["left_shoulder"], k["left_elbow"], k["left_wrist"]], 92, ARM),
            el(440, 565, 70, 55, TORSO),
            el(340, 878, 50, 22, "#989898"),
            el(462, 892, 58, 26, HAND),
            el(372, 502, 22, 42, EAR),
            el(300, 490, 100, 120, HEAD, -8),
            el(292, 512, 20, 12, EYE),
            el(240, 516, 16, 11, EYE),
            limb([(232, 528), (222, 552)], 5, FEATURE),
            path("M240,590 Q262,604 286,590", "none", FEATURE, 5),
        ]

    def helmet():
        return [
            path("M200,450 C200,330 420,320 410,460 Z", HELMET, "#3b2a1c", 5),
            limb([(300, 352), (380, 452)], 24, HELMET_DARK),
            el(290, 458, 150, 24, HELMET, -6),
        ]

    def vest():
        return [
            poly(
                [
                    (310, 590),
                    (360, 500),
                    (440, 490),
                    (780, 420),
                    (850, 470),
                    (840, 500),
                    (500, 600),
                    (460, 640),
                    (420, 600),
                ],
                VEST,
            ),
            poly([(520, 470), (580, 460), (610, 560), (550, 575)], STRIPE),
            poly([(680, 440), (730, 432), (745, 515), (700, 528)], STRIPE),
        ]

    return (
        "three_quarter",
        "Camera on the floor at 45° to the side of the player (in front and to the player's right; the game mirrors the sprite for the other side), about 2 m away, 30–50 cm high. The player is at the top of a push-up. We see the head in a three-quarter view looking down-forward to the left of the picture, both shoulders (the far one partly hidden), the near arm in full, and the torso running diagonally away to the hips on the right, the legs beyond.",
        k,
        body,
        helmet,
        vest,
    )


def view_bottom():
    k = {
        "nose": (512, 742),
        "left_eye": (466, 700),
        "right_eye": (558, 700),
        "left_ear": (396, 690),
        "right_ear": (628, 690),
        "left_shoulder": (300, 720),
        "right_shoulder": (724, 720),
        "left_elbow": (190, 790),
        "right_elbow": (834, 790),
        "left_wrist": (300, 900),
        "right_wrist": (724, 900),
        "left_hip": (440, 560),
        "right_hip": (584, 560),
    }

    def body():
        return [
            poly([(240, 740), (440, 552), (584, 552), (784, 740)], TORSO),
            limb([k["left_shoulder"], k["left_elbow"], k["left_wrist"]], 88, ARM),
            limb([k["right_shoulder"], k["right_elbow"], k["right_wrist"]], 88, ARM),
            el(300, 725, 82, 58, TORSO),
            el(724, 725, 82, 58, TORSO),
            el(300, 912, 62, 26, HAND),
            el(724, 912, 62, 26, HAND),
            el(396, 692, 22, 44, EAR),
            el(628, 692, 22, 44, EAR),
            el(512, 690, 112, 132, HEAD),
            el(466, 700, 26, 15, EYE),
            el(558, 700, 26, 15, EYE),
            limb([(512, 715), (512, 755)], 5, FEATURE),
            path("M476,785 Q512,805 548,785", "none", FEATURE, 5),
        ]

    def helmet():
        return [
            path("M390,640 C390,500 634,500 634,640 Z", HELMET, "#3b2a1c", 5),
            limb([(512, 528), (512, 638)], 26, HELMET_DARK),
            el(512, 646, 150, 24, HELMET),
        ]

    def vest():
        return [
            poly(
                [
                    (226, 760),
                    (290, 665),
                    (440, 552),
                    (584, 552),
                    (734, 665),
                    (798, 760),
                    (690, 742),
                    (512, 640),
                    (334, 742),
                ],
                VEST,
            ),
            poly(
                [
                    (300, 690),
                    (430, 590),
                    (594, 590),
                    (724, 690),
                    (700, 705),
                    (512, 615),
                    (324, 705),
                ],
                STRIPE,
            ),
        ]

    return (
        "bottom",
        "Camera on the floor in front of the player, as in front_low, but at the BOTTOM of the push-up: the chest is near the floor, the elbows are bent and point outwards, the shoulders are low and the head is close to the floor, chin a bit forward, so that we see more of the face and the front of the helmet.",
        k,
        body,
        helmet,
        vest,
    )


def view_upright():
    k = {
        "nose": (512, 290),
        "left_eye": (472, 252),
        "right_eye": (552, 252),
        "left_ear": (420, 262),
        "right_ear": (604, 262),
        "left_shoulder": (330, 450),
        "right_shoulder": (694, 450),
        "left_elbow": (300, 650),
        "right_elbow": (724, 650),
        "left_wrist": (296, 830),
        "right_wrist": (728, 830),
        "left_hip": (420, 840),
        "right_hip": (604, 840),
    }

    def body():
        return [
            limb([(452, 840), (444, 1040)], 110, LEG),
            limb([(572, 840), (580, 1040)], 110, LEG),
            poly([(300, 470), (370, 410), (654, 410), (724, 470), (650, 870), (374, 870)], TORSO),
            limb([k["left_shoulder"], k["left_elbow"], k["left_wrist"]], 84, ARM),
            limb([k["right_shoulder"], k["right_elbow"], k["right_wrist"]], 84, ARM),
            el(330, 455, 62, 50, TORSO),
            el(694, 455, 62, 50, TORSO),
            el(296, 850, 36, 44, HAND),
            el(728, 850, 36, 44, HAND),
            limb([(512, 360), (512, 420)], 90, HEAD),
            el(420, 265, 22, 42, EAR),
            el(604, 265, 22, 42, EAR),
            el(512, 252, 96, 118, HEAD),
            el(472, 252, 24, 13, EYE),
            el(552, 252, 24, 13, EYE),
            limb([(512, 268), (512, 300)], 5, FEATURE),
            path("M480,326 Q512,344 544,326", "none", FEATURE, 5),
        ]

    def helmet():
        return [
            path("M408,222 C408,90 616,90 616,222 Z", HELMET, "#3b2a1c", 5),
            limb([(512, 112), (512, 220)], 26, HELMET_DARK),
            el(512, 226, 132, 22, HELMET),
        ]

    def vest():
        return [
            poly(
                [
                    (300, 472),
                    (372, 412),
                    (452, 412),
                    (512, 520),
                    (572, 412),
                    (652, 412),
                    (724, 472),
                    (660, 880),
                    (364, 880),
                ],
                VEST,
            ),
            poly([(326, 640), (698, 640), (690, 684), (334, 684)], STRIPE),
            poly([(342, 760), (682, 760), (676, 804), (348, 804)], STRIPE),
        ]

    return (
        "upright",
        "The player stands (or kneels) upright, facing the camera, about 2 m away, in the menus: the head, the shoulders, the arms hanging down and the torso to the hips are seen, the face looking at the camera. The game mirrors the picture, as a mirror.",
        k,
        body,
        helmet,
        vest,
    )


# The box around the head of each view, with the ears (left, top, right, bottom), in the pixels
# of the template: the helmet follows the head which the head detector finds (YOLOX), which is
# calmer than the key points of the face.
HEADS = {
    "front_low": (378, 342, 646, 598),
    "front_high": (388, 492, 636, 728),
    "three_quarter": (198, 368, 402, 612),
    "bottom": (374, 558, 650, 822),
    "upright": (398, 134, 626, 370),
}

# The push-up views, in the order of the panels of a 2x2 painting (see cut_worker.py).
VIEWS = [view_front_low(), view_front_high(), view_three_quarter(), view_bottom()]
# The player upright (in the menus), painted on its own.
UPRIGHT_VIEWS = [view_upright()]
ALL_VIEWS = VIEWS + UPRIGHT_VIEWS
