import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))

import sync


class SyncTest(unittest.TestCase):
    def test_the_newest_release_is_by_number_not_by_text(self):
        listing = "aa\trefs/tags/runelite-parent-1.9.9\nbb\trefs/tags/runelite-parent-1.12.10\ncc\trefs/tags/runelite-parent-1.12.9\n"
        self.assertEqual(sync.newest_release(listing), ("1.12.10", "bb"))
        annotated = "aa\trefs/tags/runelite-parent-1.0\nbb\trefs/tags/runelite-parent-1.0^{}\n"
        self.assertEqual(sync.newest_release(annotated), ("1.0", "bb"))
        with self.assertRaises(sync.Unexpected):
            sync.newest_release("aa\trefs/heads/master\n")

    def test_quests_come_in_order_of_their_ids(self):
        quests = [f'\tQUEST_{number}({number}, "Quest {number}"),' for number in range(300, 0, -1)]
        self.assertEqual(sync.quest_ids("\n".join(quests)), list(range(1, 301)))
        for broken in ("enum Quest {}", "\n".join(quests + quests[:1])):
            with self.assertRaises(sync.Unexpected):
                sync.quest_ids(broken)

    def test_a_worn_item_is_the_item_itself_not_its_noted_copy(self):
        pairs = [(f"WORN_{number}", f"HELD_{number}") for number in range(60)]
        java = "\n".join(f"put(ItemID.{worn}, ItemID.{held})." for worn, held in pairs)
        ids = [f"public static final int {worn} = {1000 + at};\nint {held} = {at};" for at, (worn, held) in enumerate(pairs)]
        noted = "class Cert { public static final int HELD_0 = 9999; }"
        self.assertEqual(sync.worn_items(java, "\n".join(ids + [noted]))[1000], 0)
        with self.assertRaises(sync.Unexpected):
            sync.worn_items(java, "\n".join(ids[1:]))

    def test_the_excluded_worlds_are_one_mask(self):
        types = "\tMEMBERS(1),\n\tDEADMAN(1 << 29),\n\tSEASONAL(1 << 30),\n\tBETA_WORLD(1 << 16),\n\tPVP_ARENA(1 << 6);"
        names = " || ".join(f"worldType == WorldType.{name}" for name in ("SEASONAL", "DEADMAN", "BETA_WORLD", "PVP_ARENA"))
        manager = f"private boolean isBadWorldType() {{ if ({names}) {{ return true; }} }}"
        self.assertEqual(sync.excluded_worlds(types, manager), 1 << 30 | 1 << 29 | 1 << 16 | 1 << 6)
        with self.assertRaises(sync.Unexpected):
            sync.excluded_worlds(types, manager.replace("DEADMAN", "LEAGUE"))

    def test_text_is_quoted_for_luau(self):
        self.assertEqual(sync.quoted('Say "hi"\\'), '"Say \\"hi\\"\\\\"')


if __name__ == "__main__":
    unittest.main()
