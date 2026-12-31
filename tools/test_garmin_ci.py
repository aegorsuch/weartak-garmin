import base64
import hashlib
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import py7zr

import garmin_ci as ci


class GarminCiTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.cache = self.root / "cache"
        self.device = self.cache / "Devices" / "testwatch"
        self.device.mkdir(parents=True)
        (self.cache / "Fonts").mkdir()
        (self.device / "compiler.json").write_text(json.dumps(
            {"partNumbers": [{"number": "006-B0001-00"}, {"number": "006-B0002-00"}]}))
        (self.device / "simulator.json").write_text(json.dumps({"fonts": [{"fonts": [
            {"filename": "required"},
            {"filename": "vector", "type": "ttf"},
            {"filename": "system", "type": "system_ttf"},
            {"filename": "bitstreamVeraSans 16"},
        ]}]}))
        (self.device / "testwatch.bin").write_bytes(b"device")
        for name in ("required.cft", "required.md5", "vector.ttf", "system.ttf", "unused.ttf"):
            (self.cache / "Fonts" / name).write_bytes(b"font")

    def iq(self, parts=("006-B0001-00", "006-B0002-00"), signature=True, extra=False,
           app_id="11111111-1111-4111-8111-111111111111"):
        folder = self.root / "iq"
        folder.mkdir(exist_ok=True)
        nodes = "".join(
            f'<iq:product partNumber="{part}" filename="{part}/test{index}.prg" '
            f'sig2="{"A" * 1024 if signature else ""}" sigFormat="rsa-4096"/>'
            for index, part in enumerate(parts))
        (folder / "manifest.xml").write_text(
            f'<iq:manifest xmlns:iq="{ci.NS["iq"]}"><iq:application id="{app_id}">'
            f'<iq:products>{nodes}</iq:products></iq:application></iq:manifest>')
        for name in ("manifest.sig2", "dev_key.pub"):
            (folder / name).write_bytes(b"synthetic signing material")
        for index, part in enumerate(parts):
            (folder / part).mkdir(exist_ok=True)
            (folder / part / f"test{index}.prg").write_bytes(b"signed-program" * 3)
            (folder / part / "debug.xml").write_bytes(b"<debug/>")
        if extra:
            (folder / "unexpected.txt").write_bytes(b"extra")
        output = self.root / "test.iq"
        with py7zr.SevenZipFile(output, "w") as archive:
            for path in folder.rglob("*"):
                if path.is_file():
                    archive.write(path, path.relative_to(folder).as_posix())
        return output

    def test_selects_only_referenced_fonts(self):
        names = {path.name for path in ci.selected_cache_files(self.cache, ["testwatch"])}
        self.assertTrue({"required.cft", "required.md5", "vector.ttf", "system.ttf"} <= names)
        self.assertNotIn("unused.ttf", names)

    def test_missing_font_fails(self):
        (self.cache / "Fonts" / "vector.ttf").unlink()
        with self.assertRaisesRegex(ValueError, "Missing referenced font"):
            ci.selected_cache_files(self.cache, ["testwatch"])

    def test_missing_device_fails(self):
        with self.assertRaisesRegex(ValueError, "Missing device file"):
            ci.selected_cache_files(self.cache, ["missingwatch"])

    def test_release_cache_includes_instinct_profile(self):
        self.assertIn("instinct3solar45mm", ci.cache_products())

    def test_store_manifests_use_distinct_application_ids(self):
        fenix_id = ci.manifest_application_id(ci.ROOT / "manifest.xml")
        instinct_id = ci.manifest_application_id(ci.ROOT / "manifest-instinct.xml")
        self.assertNotEqual(fenix_id, instinct_id)

    def test_archive_is_deterministic_and_no_overwrite(self):
        one, two = self.root / "one.zip", self.root / "two.zip"
        with patch.object(ci, "cache_products", return_value=["testwatch"]):
            ci.package_cache(self.cache, one)
            ci.package_cache(self.cache, two)
            self.assertEqual(ci.digest(one), ci.digest(two))
            with self.assertRaisesRegex(ValueError, "overwrite"):
                ci.package_cache(self.cache, one)
        with zipfile.ZipFile(one) as archive:
            self.assertTrue(all(name.startswith(("Devices/testwatch/", "Fonts/"))
                                for name in archive.namelist()))

    def test_unsafe_archive_fails(self):
        path = self.root / "unsafe.zip"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("../escape", b"bad")
        with self.assertRaisesRegex(ValueError, "Unsafe archive"):
            ci.extract_zip(path, self.root / "output")

    def test_unconfigured_pin_never_downloads(self):
        with patch.dict(os.environ, {"GARMIN_DEVICE_PACKAGE_SHA256": "PENDING"}), \
                patch.object(ci, "download") as download:
            with self.assertRaisesRegex(ValueError, "approval"):
                ci.provision(self.root / "provision")
            download.assert_not_called()

    def test_authenticated_redirect_fails(self):
        with self.assertRaisesRegex(ValueError, "redirects"):
            ci.NoRedirect().redirect_request(None, None, 302, "", {}, "https://example.com")

    def test_valid_export_covers_all_hardware_variants(self):
        self.assertEqual(ci.validate_iq(self.iq(), ["testwatch"], self.cache), 2)

    def test_exported_application_id_must_match_store_manifest(self):
        self.assertEqual(
            ci.validate_iq(self.iq(), ["testwatch"], self.cache,
                           "11111111-1111-4111-8111-111111111111"),
            2)
        with self.assertRaisesRegex(ValueError, "application ID"):
            ci.validate_iq(self.iq(), ["testwatch"], self.cache,
                           "22222222-2222-4222-8222-222222222222")

    def test_incomplete_export_fails(self):
        with self.assertRaisesRegex(ValueError, "hardware variants"):
            ci.validate_iq(self.iq(parts=("006-B0001-00",)), ["testwatch"], self.cache)

    def test_duplicate_part_export_fails(self):
        with self.assertRaisesRegex(ValueError, "hardware variants"):
            ci.validate_iq(self.iq(parts=("006-B0001-00", "006-B0001-00")),
                           ["testwatch"], self.cache)

    def test_exported_part_for_wrong_target_fails(self):
        other = self.cache / "Devices" / "otherwatch"
        other.mkdir()
        (other / "compiler.json").write_text(json.dumps(
            {"partNumbers": [{"number": "006-B9999-00"}]}))
        with self.assertRaisesRegex(ValueError, "hardware variants"):
            ci.validate_iq(self.iq(parts=("006-B9999-00",)), ["testwatch"], self.cache)

    def test_extracts_each_signed_prg_with_target_and_part_name(self):
        output = self.root / "artifacts"
        output.mkdir()
        iq = self.iq()
        variants = ci.extract_iq_programs(
            iq, ["testwatch"], self.cache, output, "5.8.4", "42")
        self.assertEqual(
            {item["artifact"] for item in variants},
            {"WearTAK-Garmin-5.8.4-p42-testwatch.prg"})
        self.assertEqual(len(list(output.iterdir())), 1)
        for index, item in enumerate(variants):
            with py7zr.SevenZipFile(iq, "r") as archive:
                factory = py7zr.io.BytesIOFactory(limit=1024)
                archive.extractall(factory=factory)
                extracted = factory.get(f"{item['part_number']}/test{index}.prg")
                extracted.seek(0)
                self.assertEqual((output / item["artifact"]).read_bytes(),
                                 extracted.read())

    def test_unsigned_export_fails(self):
        with self.assertRaisesRegex(ValueError, "signed IQ"):
            ci.validate_iq(self.iq(signature=False), ["testwatch"], self.cache)

    def test_tactix7_alias_preserves_shared_target_parts_and_binaries(self):
        self.device.rename(self.device.parent / "fenix7x")
        output = self.root / "artifacts"
        output.mkdir()
        variants = ci.extract_iq_programs(
            self.iq(), ["fenix7x"], self.cache, output, "5.8.4", "42")
        self.assertEqual(len(variants), 2)
        self.assertEqual(len(list(output.iterdir())), 1)
        for item in variants:
            self.assertEqual(item["product"], "fenix7x")
            self.assertEqual(item["model"], "Fenix 7X / Tactix 7 (MIP/Solar)")
            self.assertEqual(item["artifact"],
                             "WearTAK-Garmin-5.8.4-p42-fenix7x.prg")
            self.assertEqual((output / item["artifact"]).read_bytes(), b"signed-program" * 3)

    def test_divergent_target_programs_fail_before_writing(self):
        output = self.root / "artifacts"
        output.mkdir()
        programs = [
            {"product": "testwatch", "data": b"one"},
            {"product": "testwatch", "data": b"two"},
        ]
        with patch.object(ci, "validated_iq_programs", return_value=programs):
            with self.assertRaisesRegex(ValueError, "Divergent signed programs"):
                ci.extract_iq_programs(None, ["testwatch"], self.cache, output, "5.8.4", "42")
        self.assertEqual(list(output.iterdir()), [])

    def test_equal_programs_on_different_targets_remain_separate(self):
        output = self.root / "artifacts"
        output.mkdir()
        programs = [
            {"product": product, "data": b"identical", "model": product,
             "part_number": f"006-B000{index}-00"}
            for index, product in enumerate(("firstwatch", "secondwatch"), 1)
        ]
        with patch.object(ci, "validated_iq_programs", return_value=programs):
            variants = ci.extract_iq_programs(
                None, ["firstwatch", "secondwatch"], self.cache, output, "5.8.4", "42")
        self.assertEqual(len(list(output.iterdir())), 2)
        self.assertNotEqual(variants[0]["artifact"], variants[1]["artifact"])
        self.assertEqual(variants[0]["sha256"], variants[1]["sha256"])

    def test_extra_export_files_fail(self):
        with self.assertRaisesRegex(ValueError, "Unexpected IQ"):
            ci.validate_iq(self.iq(extra=True), ["testwatch"], self.cache)

    def test_renamed_prg_is_not_iq(self):
        path = self.root / "fake.iq"
        path.write_bytes(b"not an archive")
        with self.assertRaises(py7zr.Bad7zFile):
            ci.validate_iq(path, ["testwatch"], self.cache)

    def test_localization(self):
        ci.validate_localization()

    def build_environment(self):
        (self.root / "source").mkdir(exist_ok=True)
        (self.root / "source" / "StandaloneApp.mc").write_text('const APP_VERSION = "5.9.0";')
        (self.root / "manifest.xml").write_text(
            f'<iq:manifest xmlns:iq="{ci.NS["iq"]}"><iq:application '
            'id="11111111-1111-4111-8111-111111111111"/></iq:manifest>')
        (self.root / "manifest-instinct.xml").write_text(
            f'<iq:manifest xmlns:iq="{ci.NS["iq"]}"><iq:application '
            'id="45f6dda2-3ce4-4212-979b-6a02b70732d0"><iq:products>'
            '<iq:product id="instinct3solar45mm"/></iq:products></iq:application></iq:manifest>')
        return {
            "GITLAB_CI": "true", "CI_PROJECT_ID": "6783",
            "CI_PROJECT_URL": "https://git.tak.gov/core/weartak-core/weartak-garmin",
            "CI_COMMIT_REF_PROTECTED": "true", "CI_COMMIT_SHA": "a" * 40,
            "CI_PIPELINE_ID": "1234", "CI_PIPELINE_IID": "42", "CI_JOB_ID": "456",
            "GARMIN_DEVELOPER_KEY_B64": base64.b64encode(b"disposable test data").decode(),
            "GARMIN_DEVELOPER_KEY_SHA256": hashlib.sha256(b"disposable test data").hexdigest(),
        }

    def test_signing_fingerprint_mismatch_never_compiles(self):
        environment = self.build_environment()
        environment["GARMIN_DEVELOPER_KEY_SHA256"] = "0" * 64
        with patch.dict(os.environ, environment), patch.object(ci, "ROOT", self.root), \
                patch.object(ci, "validate_localization"), \
                patch.object(ci.subprocess, "check_output", return_value="a" * 40), \
                patch.object(ci.subprocess, "run") as run:
            with self.assertRaisesRegex(ValueError, "signing key SHA256"):
                ci.build(self.root / "sdk", self.root / "home", self.root / "output")
            self.assertEqual(run.call_count, 1)  # Only git diff, never Java.
        self.assertFalse((self.root / "output" / "release-build.json").exists())

    def test_build_uses_export_semantics_and_truthful_iid_provenance(self):
        environment = self.build_environment()
        commands = []
        def execute(command, **kwargs):
            commands.append(command)
            if command[0] == "java":
                Path(command[command.index("-o") + 1]).write_bytes(b"synthetic validated IQ")
        output = self.root / "output"
        with patch.dict(os.environ, environment), patch.object(ci, "ROOT", self.root), \
                patch.object(ci, "validate_localization"), \
                patch.object(ci, "products", return_value=["testwatch"]), \
                patch.object(ci, "extract_iq_programs") as extract, \
                patch.object(ci.subprocess, "check_output", return_value="a" * 40), \
                patch.object(ci.subprocess, "run", side_effect=execute):
            def write_programs(_iq, _products, _cache, output, _version, _iid,
                               expected_app_id=None):
                result = []
                for part in ("006-B0001-00", "006-B0002-00"):
                    name = "WearTAK-Garmin-5.9.0-p42-testwatch.prg"
                    path = output / name
                    path.write_bytes(b"signed program bytes")
                    result.append({"product": "testwatch", "part_number": part,
                                   "model": "testwatch", "artifact": name,
                                   "sha256": ci.digest(path)})
                return result
            extract.side_effect = write_programs
            ci.build(self.root / "sdk", self.root / "home", output)
        java = commands[-1]
        self.assertIn("-e", java)
        self.assertIn("-Djava.awt.headless=true", java)
        self.assertFalse(Path(java[java.index("-y") + 1]).exists())
        record = json.loads((output / "release-build.json").read_text())
        self.assertEqual(record["schema"], 4)
        self.assertEqual(record["pipeline_iid"], "42")
        self.assertEqual(record["pipeline_id"], "1234")
        self.assertEqual(record["tests"], "not-run-headless-linux")
        self.assertEqual(record["hardware_variants"], 2)
        self.assertEqual(len(record["devices"]), 2)
        self.assertEqual(record["version"], "5.9.0")
        self.assertEqual(record["artifacts"][0]["name"], "WearTAK-Garmin-5.9.0-p42.iq")
        self.assertEqual(len(record["artifacts"]), 3)
        sums = (output / "SHA256SUMS.txt").read_text().splitlines()
        self.assertEqual(len(sums), 2)

    def test_tagged_build_exports_a_separate_instinct_store_package(self):
        environment = self.build_environment()
        environment["CI_COMMIT_TAG"] = "v5.9.0"
        commands = []
        def execute(command, **kwargs):
            commands.append(command)
            if command[0] == "java":
                Path(command[command.index("-o") + 1]).write_bytes(b"synthetic validated IQ")
        output = self.root / "tagged-output"

        def product_ids(manifest=ci.ROOT / "manifest.xml"):
            return (["instinct3solar45mm"] if Path(manifest).name == "manifest-instinct.xml"
                    else ["testwatch"])

        def write_programs(iq_path, device_ids, _cache, destination, version, iid,
                           expected_app_id=None):
            self.assertIn(expected_app_id, {
                "11111111-1111-4111-8111-111111111111",
                "45f6dda2-3ce4-4212-979b-6a02b70732d0",
            })
            results = []
            product = device_ids[0]
            for part in ("006-B0001-00", "006-B0002-00"):
                name = f"WearTAK-Garmin-{version}-p{iid}-{product}.prg"
                path = destination / name
                path.write_bytes(b"signed program bytes " + product.encode("ascii"))
                results.append({
                    "product": product, "part_number": part, "model": product,
                    "artifact": name, "sha256": ci.digest(path),
                })
            return results

        with patch.dict(os.environ, environment), patch.object(ci, "ROOT", self.root), \
                patch.object(ci, "validate_localization"), \
                patch.object(ci, "products", side_effect=product_ids), \
                patch.object(ci, "extract_iq_programs", side_effect=write_programs), \
                patch.object(ci.subprocess, "check_output", return_value="a" * 40), \
                patch.object(ci.subprocess, "run", side_effect=execute):
            ci.build(self.root / "sdk", self.root / "home", output)

        exports = [command for command in commands if command[0] == "java"]
        self.assertEqual(len(exports), 2)
        self.assertTrue(all("-e" in command for command in exports))
        instinct_command = next(command for command in exports
                                if any(Path(argument).name == "monkey-instinct.jungle"
                                       for argument in command))
        instinct_iq = Path(instinct_command[instinct_command.index("-o") + 1])
        self.assertEqual(instinct_iq.name,
                         "WearTAK-Garmin-Instinct-5.9.0-p42.iq")
        self.assertTrue(
            instinct_command[instinct_command.index("-y") + 1].endswith("developer_key.der"))

        record = json.loads((output / "release-build.json").read_text())
        self.assertEqual(record["schema"], 6)
        self.assertEqual(record["instinct_distribution"]["application_id"],
                         "45f6dda2-3ce4-4212-979b-6a02b70732d0")
        self.assertEqual(record["instinct_distribution"]["product"], "instinct3solar45mm")
        self.assertEqual(record["instinct_distribution"]["iq_artifact"], instinct_iq.name)
        self.assertEqual(len(record["instinct_distribution"]["devices"]), 2)
        self.assertEqual(len(record["artifacts"]), 5)
        sums = (output / "SHA256SUMS.txt").read_text().splitlines()
        self.assertEqual(len(sums), 4)
        self.assertTrue((output / record["instinct_distribution"]["devices"][0]["artifact"]).is_file())

    def test_unprotected_build_never_reads_key(self):
        with patch.dict(os.environ, {"GITLAB_CI": "false"}):
            with self.assertRaisesRegex(ValueError, "protected canonical"):
                ci.build(self.root / "sdk", self.root / "home", self.root / "output")


if __name__ == "__main__":
    unittest.main()
