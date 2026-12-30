"""Regressionstests fuer voneinander unabhaengige GitLab-Gruppen."""
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("manage_terraform", Path(__file__).with_name("manage-terraform.py"))
module = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = module
spec.loader.exec_module(module)


class GitLabGroupsTest(unittest.TestCase):
    def setUp(self):
        self.manager = module.TerraformManager()
        self.manager.config = self.manager.defaults()
        self.manager.config["GIT_ACCESS_TOKEN"] = "test-token"

    def test_inaccessible_group_does_not_hide_accessible_projects(self):
        for failed_provider in ("alteon", "netscaler"):
            with self.subTest(failed_provider=failed_provider):
                def respond(endpoint, **kwargs):
                    if self.manager.get_gitlab_group_path(failed_provider).replace("/", "%2F") in endpoint:
                        return module.ApiResult(403, "{}")
                    return module.ApiResult(200, json.dumps([{"id": 1, "path_with_namespace": "available/project"}]))
                with patch.object(self.manager, "api_request", side_effect=respond):
                    projects = self.manager.list_gitlab_projects_data()
                self.assertEqual(len(projects), 1)
                self.assertNotEqual(projects[0]["_terraform_provider"], failed_provider)

    def test_disabled_group_is_not_requested(self):
        self.manager.config["GIT_GROUP_URL_ALTEON"] = ""
        with patch.object(self.manager, "api_request", return_value=module.ApiResult(200, "[]")) as api:
            self.assertEqual(self.manager.list_gitlab_projects_data(), [])
        self.assertEqual(api.call_count, 1)
        self.assertIn("netscalerADC", api.call_args.args[0])

    def test_no_access_returns_failure(self):
        with patch.object(self.manager, "api_request", return_value=module.ApiResult(404, "{}")):
            self.assertIsNone(self.manager.list_gitlab_projects_data())

    def test_missing_and_empty_provider_config_remain_disabled(self):
        with tempfile.TemporaryDirectory() as directory:
            config = Path(directory) / "manager.conf"
            config.write_text('GIT_GROUP_URL_ALTEON=""\n')
            manager = module.TerraformManager(config)
            with patch.object(manager, "validate_config"):
                manager.load_config()
            self.assertEqual(manager.config["GIT_GROUP_URL_ALTEON"], "")
            self.assertEqual(manager.config["GIT_GROUP_URL_NETSCALER"], "")

    def test_timeout_returns_api_failure(self):
        with patch.object(module.request, "urlopen", side_effect=TimeoutError("timed out")):
            self.assertEqual(self.manager.api_request("/user").status_code, 0)


if __name__ == "__main__":
    unittest.main()
