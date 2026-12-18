"""Offline fixture tests for both supported product feed formats."""

import importlib.util
import sys
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[2] / "scripts/catalog-import.py"
sys.path.insert(0, str(SCRIPT.parent))
SPEC = importlib.util.spec_from_file_location("catalog_import", SCRIPT)
CATALOG = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CATALOG)

SOURCE = {
    "source": "fixture",
    "merchant": "Example store",
    "country": "cz",
    "currency": "CZK",
}


class CatalogImportTests(unittest.TestCase):
    def test_heureka_feed(self):
        data = b"""<SHOP><SHOPITEM>
            <ITEM_ID>123</ITEM_ID>
            <PRODUCTNAME>Example headphones</PRODUCTNAME>
            <URL>https://example.org/product</URL>
            <IMGURL>https://example.org/photo.jpg</IMGURL>
            <PRICE_VAT>1299.90</PRICE_VAT>
            <MANUFACTURER>Example brand</MANUFACTURER>
            <CATEGORYTEXT>Electronics</CATEGORYTEXT>
        </SHOPITEM></SHOP>"""
        rows = CATALOG.parse_feed(data, SOURCE)
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0][3], "Example headphones")
        self.assertEqual(rows[0][4], "Example brand")
        self.assertEqual(rows[0][8], 129990)
        self.assertEqual(rows[0][9], "https://example.org/photo.jpg")

    def test_google_rss_feed(self):
        data = b"""<rss xmlns:g="http://base.google.com/ns/1.0"><channel>
          <item><g:id>321</g:id><g:title>Example product</g:title>
          <g:link>https://example.org/item</g:link>
          <g:price>1 299.00 EUR</g:price>
          <g:image_link>https://example.org/img</g:image_link></item>
        </channel></rss>"""
        rows = CATALOG.parse_feed(data, SOURCE)
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0][7:9], ["EUR", 129900])

    def test_no_net_price_as_gross(self):
        data = b"""<SHOP><SHOPITEM>
          <PRODUCT>Test</PRODUCT><URL>https://example.org/item</URL>
          <PRICE>100</PRICE>
        </SHOPITEM></SHOP>"""
        self.assertIsNone(CATALOG.parse_feed(data, SOURCE)[0][8])

    def test_missing_link_and_empty_feed(self):
        self.assertEqual(CATALOG.parse_feed(b"<SHOP/>", SOURCE), [])
        self.assertEqual(
            CATALOG.parse_feed(b"<SHOP><SHOPITEM><PRODUCT>x</PRODUCT></SHOPITEM></SHOP>", SOURCE),
            [],
        )


class CatalogConnectionTests(unittest.TestCase):
    def test_local_client_does_not_need_docker(self):
        with patch.object(CATALOG.shutil, "which", return_value="/usr/bin/psql"), \
             patch.object(CATALOG, "env_value", return_value="test-password"), \
             patch.object(CATALOG.subprocess, "run") as run:
            CATALOG.run_psql(["-c", "SELECT 1"], check=True)

        command = run.call_args.args[0]
        self.assertEqual(command[:5], ["psql", "-h", "127.0.0.1", "-p", "5433"])
        self.assertIn("-w", command)
        self.assertNotIn("test-password", command)
        self.assertEqual(run.call_args.kwargs["env"]["PGPASSWORD"], "test-password")

    def test_existing_docker_access_is_supported(self):
        with patch.object(CATALOG.shutil, "which", side_effect=lambda name: name if name == "docker" else None), \
             patch.object(CATALOG.subprocess, "run", return_value=subprocess.CompletedProcess([], 0)):
            command, environment = CATALOG.psql_connection()

        self.assertEqual(command[:2], ["docker", "compose"])
        self.assertNotIn("sudo", command)
        self.assertIsNone(environment)

    def test_inaccessible_docker_never_prompts_for_sudo(self):
        with patch.object(CATALOG.shutil, "which", side_effect=lambda name: name if name == "docker" else None), \
             patch.object(CATALOG.subprocess, "run", return_value=subprocess.CompletedProcess([], 1)) as run:
            with self.assertRaises(CATALOG.CatalogDatabaseError):
                CATALOG.psql_connection()

        run.assert_called_once()
        self.assertEqual(run.call_args.args[0], ["docker", "info"])


if __name__ == "__main__":
    unittest.main()
