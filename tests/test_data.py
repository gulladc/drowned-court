import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def load(path):
    return json.loads(Path(path).read_text())


def sheet(name):
    return load(ROOT / "assets" / "sprites" / f"{name}.json")


class DataTests(unittest.TestCase):
    def test_atmosphere(self):
        a = load(ROOT / "data" / "atmosphere.json")
        for section in ("ambient", "moon", "fog", "grade", "candle", "wet_floor", "mist", "dust", "embers"):
            self.assertIn(section, a)
        self.assertEqual(len(a["ambient"]["color"]), 3)
        self.assertGreater(a["candle"]["energy"], 0)
        self.assertTrue(0.0 <= a["wet_floor"]["coverage"] <= 1.0)

    def test_player(self):
        p = load(ROOT / "data" / "player.json")
        for k in ("sheet", "max_health", "move_speed", "radius", "attack", "dash"):
            self.assertIn(k, p)
        for k in ("damage", "range", "arc_degrees", "hit_time", "knockback", "lunge"):
            self.assertIn(k, p["attack"])
        for k in ("speed", "duration", "cooldown", "invuln"):
            self.assertIn(k, p["dash"])
        anims = sheet(p["sheet"])["animations"]
        for a in ("idle_e", "walk_e", "attack_e"):
            self.assertIn(a, anims)

    def test_enemies(self):
        files = sorted((ROOT / "data" / "enemies").glob("*.json"))
        self.assertTrue(files)
        for f in files:
            e = load(f)
            for k in ("id", "sheet", "hp", "speed", "radius", "attack"):
                self.assertIn(k, e, f.name)
            attacks = [e["attack"]] + e.get("extra_attacks", [])
            for atk in attacks:
                for k in ("range", "arc_degrees", "hit_time", "duration", "damage", "cooldown"):
                    self.assertIn(k, atk, f.name)
                self.assertIn(atk.get("type", "melee"), ("melee", "seals", "dash", "wave", "echoes"), f.name)
                self.assertLess(atk["hit_time"], atk["duration"], f.name)
                if "use_range" in atk:
                    lo, hi = atk["use_range"]
                    self.assertLess(lo, hi, f.name)
                if atk.get("type") == "seals":
                    self.assertGreater(atk["count"], 0, f.name)
                    self.assertGreater(atk["seal_delay"], 0, f.name)
            anims = sheet(e["sheet"])["animations"]
            self.assertTrue((ROOT / "assets" / "sprites" / sheet(e["sheet"])["image"]).exists())
            if "corpse" in e:
                self.assertTrue((ROOT / e["corpse"]["texture"].replace("res://", "")).exists(), f.name)
            for name in e.get("anims", {}).values():
                if e.get("directional"):
                    for side in ("e", "s", "n"):
                        self.assertIn(f"{name}_{side}", anims, f.name)
                else:
                    self.assertIn(name, anims, f.name)

    def test_run_rooms_and_pacts(self):
        run = load(ROOT / "data" / "run.json")
        enemy_ids = {load(f)["id"] for f in (ROOT / "data" / "enemies").glob("*.json")}
        for room_id in run["rooms"]:
            room = load(ROOT / "data" / "rooms" / f"{room_id}.json")
            self.assertEqual(room["id"], room_id)
            self.assertIn(room["type"], ("combat", "sanctum", "boss"))
            self.assertEqual(len(room["hero_start"]), 2)
            for wave in room["waves"]:
                for enemy_id, count in wave.items():
                    self.assertIn(enemy_id, enemy_ids, room_id)
                    self.assertGreater(count, 0)
        self.assertEqual(load(ROOT / "data" / "rooms" / f"{run['rooms'][-1]}.json")["type"], "boss")
        allowed = {"damage", "move_speed", "max_health", "dash_cooldown", "attack_range", "lifesteal",
                   "pickup_heal", "enemy_speed", "enemy_damage", "drop_chance", "hurt_taken", "sanity_loss",
                   "crit_chance", "insane_damage", "regen", "kill_heal", "hit_slow"}
        pacts = [load(f) for f in (ROOT / "data" / "pacts").glob("*.json")]
        self.assertGreaterEqual(len(pacts), 3)
        for pact in pacts:
            for key in ("id", "name", "patron", "boon", "curse", "sanity_cost", "effects"):
                self.assertIn(key, pact)
            self.assertTrue(set(pact["effects"]) <= allowed, pact["id"])
        patrons = {}
        for pact in pacts:
            patrons.setdefault(pact["patron"], []).append(pact)
        self.assertGreaterEqual(len(patrons), 3)
        for name, group in patrons.items():
            self.assertGreaterEqual(len(group), 4, name)  # every patron has a real choice of pacts
        ids = [p["id"] for p in pacts]
        self.assertEqual(len(ids), len(set(ids)))
        for pact in pacts:  # a pact is a trade: every one carries a boon and a curse worth reading
            self.assertGreater(len(pact["effects"]), 1, pact["id"])

    def test_sanity(self):
        s = load(ROOT / "data" / "sanity.json")
        self.assertGreater(s["loss_accel"], 0)
        mins = [st["min"] for st in s["states"]]
        self.assertEqual(mins, sorted(mins, reverse=True))  # checked top-down, so highest threshold first
        self.assertEqual(mins[-1], 0)
        for st in s["states"]:
            for k in ("id", "label", "min", "damage", "move_speed", "witness_drain", "color", "aura", "flavor"):
                self.assertIn(k, st)
            self.assertEqual(len(st["color"]), 3)
        for k in ("slow_scale", "slow_seconds_first", "slow_seconds", "hold_first", "hold"):
            self.assertIn(k, s["threshold"])
        for k in ("fog_density", "fog_color", "saturation", "ambient_color", "vignette", "distortion", "smoothing"):
            self.assertIn(k, s["presentation"])
        # the slippery slope must actually slope: a pact costs more the emptier the mind
        accel = lambda sanity: 1 + s["loss_accel"] * (1 - sanity / 100)  # noqa: E731
        self.assertLess(accel(100), accel(50))
        self.assertLess(accel(50), accel(10))

    def test_manor(self):
        manor = load(ROOT / "data" / "manor.json")
        pact_ids = {f.stem for f in (ROOT / "data" / "pacts").glob("*.json")}
        allowed = {"damage", "move_speed", "max_health", "dash_cooldown", "attack_range", "lifesteal", "pickup_heal",
                   "enemy_speed", "enemy_damage", "drop_chance", "hurt_taken", "sanity_loss", "crit_chance",
                   "insane_damage", "regen", "kill_heal", "hit_slow", "coin_gain"}
        abilities = load(ROOT / "data" / "abilities.json")
        ability_ids = {a["id"] for a in abilities["abilities"] + abilities["planned"]}
        ids, unlocked, taught = set(), [], []
        vendor_data = load(ROOT / "data" / "vendor.json")
        item_ids = {i["id"] for i in vendor_data["items"]}
        unlocked_items = []
        for room in manor["rooms"]:
            self.assertNotIn(room["id"], ids)
            ids.add(room["id"])
            self.assertIn(room["kind"], ("shelf", "altar", "tomb", "yard", "pantry"))
            costs = [t["cost"] for t in room["tiers"]]
            self.assertEqual(costs, sorted(costs), room["id"])  # each tier costs at least as much as the last
            for t in room["tiers"]:
                for k in ("name", "cost", "perk", "effects", "note"):
                    self.assertIn(k, t)
                self.assertTrue(set(t["effects"]) <= allowed, t["name"])
                vendor = t.get("vendor", {})
                self.assertTrue(set(vendor) <= {"unlock", "stock", "price"}, t["name"])
                for iid in vendor.get("unlock", []):
                    self.assertIn(iid, item_ids)
                    unlocked_items.append(iid)
                for pid in t.get("unlock_pacts", []):
                    self.assertIn(pid, pact_ids)
                    unlocked.append(pid)
                for aid in t.get("unlock_abilities", []):
                    self.assertIn(aid, ability_ids)  # built or planned
                    self.assertNotIn(aid, abilities["starters"])
                    taught.append(aid)
        self.assertEqual(len(unlocked), len(set(unlocked)))  # a pact is unlocked once
        self.assertEqual(len(taught), len(set(taught)))  # and an ability taught once
        locked = {i["id"] for i in vendor_data["items"] if i.get("locked")}
        self.assertEqual(sorted(unlocked_items), sorted(locked))  # every locked item is unlocked by exactly one tier
        total = sum(t["cost"] for r in manor["rooms"] for t in r["tiers"])
        self.assertGreaterEqual(total, 3500)  # pacing: ~140 coin per winning run, so 25+ runs for what is built
        self._check_layout(ids)
        start = pact_ids - set(unlocked)
        self.assertGreaterEqual(len(start), 6)  # enough to fill a Sanctum offer of three with some choice
        patrons = {}
        for pid in start:
            patron = load(ROOT / "data" / "pacts" / f"{pid}.json")["patron"]
            patrons[patron] = patrons.get(patron, 0) + 1
        self.assertGreaterEqual(len(patrons), 3)  # every patron is there from the first run
        for f in (ROOT / "data" / "enemies").glob("*.json"):
            coin = load(f).get("coin")
            if coin is not None:
                self.assertEqual(len(coin), 2)
                self.assertLessEqual(coin[0], coin[1])

    def test_room_shapes(self):
        # every shape each room may take keeps the door and the hero's start on the floor, and leaves one connected floor
        shapes = load(ROOT / "data" / "room_shapes.json")
        run = load(ROOT / "data" / "run.json")
        for room_id in run["rooms"]:
            room = load(ROOT / "data" / "rooms" / f"{room_id}.json")
            w, h = room.get("size", [16, 12])
            for shape_id in room.get("shapes", ["hall"]):
                self.assertIn(shape_id, shapes, room_id)
                for mirror in (False, True):
                    cuts = []
                    for x0, z0, x1, z1 in shapes[shape_id]:
                        if mirror:
                            x0, x1 = 1 - x1, 1 - x0
                        cuts.append((-w / 2 + x0 * w, -h / 2 + z0 * h, -w / 2 + x1 * w, -h / 2 + z1 * h))

                    def free(x, z, margin):
                        if abs(x) > w / 2 - margin or abs(z) > h / 2 - margin:
                            return False
                        return not any(a - margin <= x < c + margin and b - margin <= z < d + margin
                                       for a, b, c, d in cuts)

                    label = f"{room_id} {shape_id} mirror={mirror}"
                    self.assertTrue(free(0.0, -h / 2 + 1.0, 0.6), label + ": door")
                    self.assertTrue(free(*room["hero_start"], 0.8), label + ": hero start")
                    if "shrine" in room:
                        self.assertTrue(free(*room["shrine"], 1.2), label + ": shrine")
                    cells = {(i, j) for i in range(int(w * 2)) for j in range(int(h * 2))
                             if free(-w / 2 + (i + 0.5) / 2, -h / 2 + (j + 0.5) / 2, 0.7)}
                    todo = [min(cells)]
                    seen = set(todo)
                    while todo:
                        i, j = todo.pop()
                        for n in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
                            if n in cells and n not in seen:
                                seen.add(n)
                                todo.append(n)
                    self.assertEqual(len(seen), len(cells), label + ": the floor is cut in two")

    def test_witness_and_shrines(self):
        w = load(ROOT / "data" / "enemies" / "pale_watcher.json")
        for k in ("trigger", "range", "charge", "burst", "cooldown"):
            self.assertIn(k, w["gaze"])
        player = load(ROOT / "data" / "player.json")
        self.assertIn(w["gaze"].get("mode", "beam"), ("beam", "projectile", "lane"))
        if w["gaze"].get("mode") == "projectile":
            for k in ("speed", "radius", "lifetime", "lock"):
                self.assertIn(k, w["gaze"])
            # the orb must be dodgeable: slower than a dash, and the charge must leave time to react
            self.assertLess(w["gaze"]["speed"], player["dash"]["speed"])
            self.assertGreaterEqual(w["gaze"]["charge"], 1.0)
            # homing must stay slight: it can curve, but never out-turn a sidestep for the whole flight
            self.assertLessEqual(w["gaze"].get("turn", 0.0), 2.0)
            self.assertLess(w["gaze"].get("home_time", 0.0), w["gaze"]["lifetime"])
        boss = load(ROOT / "data" / "enemies" / "drowned_matriarch.json")
        self.assertEqual(boss["gaze"]["trigger"], "phase")
        g = boss["gaze"]
        self.assertEqual(g.get("mode"), "lane")  # the boss stare must be dodgeable, not a hitscan tax
        for k in ("lock", "width_min", "width_max"):
            self.assertIn(k, g)
        self.assertGreaterEqual(g["charge"] * (1 - g["lock"]), 0.6)  # time between the lane locking and landing
        self.assertGreaterEqual(g["width_max"], g["width_min"])
        self.assertLessEqual(g["width_max"], 2.4)  # a lane the hero can step out of
        self.assertTrue(boss["phases"])  # a phase-triggered stare needs phases to fire on
        # pacts must be worth thinking about: every cost at least 15 base
        for f in (ROOT / "data" / "pacts").glob("*.json"):
            self.assertGreaterEqual(load(f)["sanity_cost"], 15, f.name)
        self.assertNotIn("sanity_on_kill", w)  # killing a Witness must not refill sanity
        self.assertGreater(w["sanity_on_hit"], 0)  # its melee hurts the mind too
        # no state may multiply Witness drain: the accelerating loss already does that (see docs/SANITY.md)
        for st in load(ROOT / "data" / "sanity.json")["states"]:
            self.assertEqual(st["witness_drain"], 1.0)
        run = load(ROOT / "data" / "run.json")
        shrines = 0
        witnesses = 0
        for room_id in run["rooms"]:
            room = load(ROOT / "data" / "rooms" / f"{room_id}.json")
            if "shrine" in room:
                shrines += 1
                self.assertEqual(len(room["shrine"]), 2)
                w, h = room.get("size", [16, 12])  # inside the room (16 x 12 unless it says), clear of the walls
                self.assertLessEqual(abs(room["shrine"][0]), w / 2 - 1.5)
                self.assertLessEqual(abs(room["shrine"][1]), h / 2 - 1.5)
            witnesses += sum(wave.get("pale_watcher", 0) for wave in room["waves"])
        self.assertGreaterEqual(shrines, 1)
        self.assertGreaterEqual(witnesses, 1)

    def test_cantor(self):
        c = load(ROOT / "data" / "enemies" / "drowned_cantor.json")
        ch = c["channel"]
        for k in ("range", "windup", "interval", "pulses", "interrupt_damage", "silence"):
            self.assertIn(k, ch)
        self.assertEqual(ch["pulses"], sorted(ch["pulses"]))  # ramps up, never down
        self.assertLess(ch["pulses"][0], ch["pulses"][-1])
        self.assertNotIn("sanity_on_kill", c)
        self.assertGreater(c["sanity_on_hit"], 0)
        # a few player hits must be able to interrupt it, and it must be killable before the song gets ugly
        player = load(ROOT / "data" / "player.json")
        hit = player["attack"]["damage"]
        self.assertLessEqual(ch["interrupt_damage"], hit * 3)
        self.assertLessEqual(c["hp"] / hit, 6)

    def test_boss_data(self):
        boss = load(ROOT / "data" / "enemies" / "drowned_matriarch.json")
        self.assertTrue(boss["boss"])
        for atk in [boss["attack"]] + boss["extra_attacks"]:
            for k in ("range", "arc_degrees", "hit_time", "duration", "damage", "cooldown"):
                self.assertIn(k, atk)
            self.assertLess(atk["hit_time"], atk["duration"])

    def test_enemy_behavior_tuning(self):
        player = load(ROOT / "data" / "player.json")
        thing = load(ROOT / "data" / "enemies" / "drowned_thing.json")
        # the hero must not be able to hit a Drowned Thing from outside its own swing's reach
        hero_r = player["radius"]
        hero_reach = player["attack"]["range"] + thing["radius"]
        self.assertGreater(thing["attack"]["range"] + hero_r, hero_reach)
        self.assertGreaterEqual(thing["knockback_resist"], 0.5)
        pup = load(ROOT / "data" / "enemies" / "tentacle_pup.json")
        self.assertGreaterEqual(pup["rush"]["recover_min"], 1.0)
        self.assertLessEqual(pup["rush"]["recover_max"], 2.0)
        cultist = load(ROOT / "data" / "enemies" / "cultist.json")
        self.assertLess(cultist["speed"], player["move_speed"])
        self.assertLess(cultist["speed"], pup["speed"])
        self.assertLessEqual(cultist["engage"]["slots"], 2)

    def test_final_stand(self):
        fs = load(ROOT / "data" / "sanity.json")["final_stand"]
        for k in ("enemy", "intro", "restore", "hero_min_health", "hero_damage_mult", "spawn_distance", "scar"):
            self.assertIn(k, fs)
        self.assertTrue(0 < fs["restore"] <= 40)  # a small refill, not a reset
        self.assertIn("sanity_loss", fs["scar"])
        self.assertGreater(fs["scar"]["sanity_loss"], 1.0)  # the scar must hurt
        hollow = load(ROOT / "data" / "enemies" / f"{fs['enemy']}.json")
        player = load(ROOT / "data" / "player.json")
        self.assertTrue(hollow["boss"])
        self.assertLess(hollow["tint"][3], 1.0)  # translucent
        self.assertGreater(hollow["scale"], 1.0)  # larger than the hero
        self.assertGreaterEqual(hollow["hp"], 200)
        self.assertEqual(hollow["sheet"], player["sheet"])  # it wears the hero's own art
        for name in hollow["anims"].values():
            for side in ("e", "s", "n"):
                self.assertIn(f"{name}_{side}", sheet(hollow["sheet"])["animations"])

    def test_hollow_moves(self):
        hollow = load(ROOT / "data" / "enemies" / "hollow_self.json")
        atks = [hollow["attack"]] + hollow["extra_attacks"]
        by_type = {}
        for a in atks:
            by_type.setdefault(a.get("type", "melee"), []).append(a)
        for kind in ("dash", "wave", "echoes"):
            self.assertIn(kind, by_type)
        for a in by_type["dash"]:
            self.assertGreaterEqual(a["hit_time"], 0.6)  # a readable wind-up
            self.assertLess(a["lock"], 1.0)
        for a in by_type["wave"]:
            self.assertLess(a["speed"], 22.0)  # slower than the hero's dash, so it can be dodged
        for a in by_type["echoes"]:
            self.assertGreaterEqual(a["echo_delay"], 0.8)
        self.assertIn("afterimage", hollow)
        self.assertLess(hollow["tint"][0] + hollow["tint"][1], hollow["tint"][2])  # violet-dominant

    def test_vendor(self):
        v = load(ROOT / "data" / "vendor.json")
        ids = [i["id"] for i in v["items"]]
        self.assertEqual(len(ids), len(set(ids)))
        self.assertIn("reroll", ids)  # sanctum_shop.gd sells it in the pact panel
        for i in v["items"]:
            for k in ("id", "name", "description", "price", "stock"):
                self.assertIn(k, i, i["id"])
            self.assertGreater(i["price"], 0)
            self.assertGreaterEqual(i["stock"], 1)
            does = [k for k in ("heal", "sanity", "effects", "reroll") if k in i]
            self.assertEqual(len(does), 1, i["id"])  # each item does one thing
            if "heal" in i:
                self.assertTrue(0 < i["heal"] <= 1)
            if "effects" in i:
                self.assertGreaterEqual(i.get("rooms", 1), 1)
        self.assertLessEqual(sum(i["price"] for i in v["items"]), 120)  # about one Sanctum's coin buys everything

    def _check_layout(self, room_ids):
        """manor_layout.json: every room is placed once, furnishings sit inside their area, spawns stand on floor."""
        lay = load(ROOT / "data" / "manor_layout.json")
        placed = [a["room"] for a in lay["areas"] if "room" in a] + lay["underground"]
        self.assertEqual(sorted(placed), sorted(room_ids))

        def inside(rect, x, z):
            return rect[0] <= x < rect[2] and rect[1] <= z < rect[3]

        sealed = {a["id"] for a in lay["areas"] if "room" not in a and a["id"] != "hall"}
        walk = [a["rect"] for a in lay["areas"] if a["id"] not in sealed]
        walk += [o["rect"] for o in lay["openings"] if "blocked" not in o] + [s["rect"] for s in lay["stairs"]]
        for a in lay["areas"]:
            for key in ("station", "basin"):
                if key in a:
                    self.assertTrue(inside(a["rect"], *a[key]), (a["id"], key))
        for name, (x, z) in lay["spawn"].items():
            self.assertTrue(any(inside(r, x, z) for r in walk), name)
        for s in lay["stairs"]:
            t, r = s["trigger"], s["rect"]
            self.assertTrue(r[0] <= t[0] and r[1] <= t[1] and t[2] <= r[2] and t[3] <= r[3], s["id"])
            self.assertIn(s["down"], ("north", "east"))
        self.assertIn("cellar", {s["id"] for s in lay["stairs"]})
        self.assertTrue(set(lay["underground"]) <= {s["id"] for s in lay["stairs"]})  # stairs lead to each

    def test_abilities(self):
        a = load(ROOT / "data" / "abilities.json")
        blood = a["blood"]
        for k in ("max", "start", "per_hit", "per_kill", "drain_per_second", "decay_delay", "decay_per_second"):
            self.assertIn(k, blood)
        self.assertTrue(0 <= blood["start"] <= blood["max"])
        self.assertLessEqual(blood["drain_per_second"], blood["decay_per_second"])  # out of combat drains at least as fast
        ids = [ab["id"] for ab in a["abilities"]]
        self.assertEqual(len(ids), len(set(ids)))
        self.assertEqual(len(a["loadout"]), 2)  # two buttons: ability_1, ability_2
        self.assertNotEqual(a["loadout"][0], a["loadout"][1])
        for slot in a["loadout"]:
            self.assertIn(slot, a["starters"])  # the default must be equippable on a fresh save
        for sid in a["starters"]:
            self.assertIn(sid, ids)
        for p in a["planned"]:  # not built yet: shown as locked, never equipped
            for k in ("id", "name", "description"):
                self.assertIn(k, p)
            self.assertNotIn(p["id"], ids)
        required = {
            "burst": ("radius", "damage", "knockback"),
            "projectile": ("speed", "range", "size", "impact_damage", "dot_dps", "dot_seconds"),
            "buff": ("duration", "leech"),
            "strike": ("health_cost", "windup", "slow", "damage", "range", "arc_degrees", "knockback"),
            "detonate": ("burst_mult", "damage"),
        }
        for ab in a["abilities"]:
            for k in ("id", "name", "description", "kind", "cost", "cooldown"):
                self.assertIn(k, ab, ab.get("id"))
            self.assertIn(ab["kind"], required, ab["id"])
            for k in required[ab["kind"]]:
                self.assertIn(k, ab, ab["id"])
            if ab["kind"] == "strike":  # paid in health, not Blood
                self.assertEqual(ab["cost"], 0, ab["id"])
                self.assertLess(ab["health_cost"], load(ROOT / "data" / "player.json")["max_health"] / 4, ab["id"])
            else:
                self.assertTrue(0 < ab["cost"] <= blood["max"], ab["id"])  # every ability must be affordable
            self.assertGreater(ab["cooldown"], 0, ab["id"])


if __name__ == "__main__":
    unittest.main()
