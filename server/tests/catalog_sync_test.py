"""Offline regression tests for the crawler search-index outbox."""

import json
import unittest
from unittest.mock import patch, call, Mock

from catalog_import_test import CATALOG


class CrawlerSyncTests(unittest.TestCase):
    def setUp(self):
        self.index = CATALOG.SearchIndex.__new__(CATALOG.SearchIndex)
        self.index.request = Mock()
        self.index.task = Mock()
        self.changes = [
            {"id": "a", "revision": 10, "offer": {"id": "a", "title": "Game"}},
            {"id": "b", "revision": 11, "offer": None},
        ]

    def test_upsert_and_delete_acknowledge_exact_revisions(self):
        records = "\n".join(json.dumps(item) for item in self.changes)
        with patch.object(CATALOG, "psql_connection", return_value=(["psql"], None)), \
                patch.object(CATALOG.subprocess, "run") as sql:
            sql.side_effect = [Mock(stdout=records), Mock(), Mock(stdout="")]
            self.index.sync_crawler()
        self.assertEqual(self.index.task.call_args_list, [
            call("POST", "/indexes/offers/documents", [{"id": "a", "title": "Game"}]),
            call("POST", "/indexes/offers/documents/delete-batch", ["b"]),
        ])
        acknowledgement = sql.call_args_list[1]
        argument = next(item for item in acknowledgement.args[0] if item.startswith("changes="))
        self.assertEqual(json.loads(argument.split("=", 1)[1]), [
            {"id": "a", "revision": 10}, {"id": "b", "revision": 11},
        ])
        self.assertIn("c.revision = a.revision", acknowledgement.kwargs["input"])

    def test_failed_publication_leaves_queue_unacknowledged(self):
        self.index.task.side_effect = RuntimeError("index unavailable")
        with patch.object(CATALOG, "psql_connection", return_value=(["psql"], None)), \
                patch.object(CATALOG.subprocess, "run") as sql:
            sql.return_value = Mock(stdout=json.dumps(self.changes[0]))
            with self.assertRaises(RuntimeError):
                self.index.sync_crawler()
        self.assertEqual(sql.call_count, 1)


if __name__ == "__main__":
    unittest.main()
