import copy
import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest

import import_services as importer


class MonitorTests(unittest.TestCase):
    def setUp(self):
        self.example = importer.ROOT.parent / 'example/service-mon/services.example.json'
        self.data = json.loads(self.example.read_text())
        self.schema = json.loads((importer.ROOT / 'services.schema.json').read_text())
        self.local = importer.network('198.51.100.0/24')
        self.remote = importer.network('203.0.113.0/24')

    def validate(self, data=None):
        value = self.data if data is None else data
        importer.validate(value, self.schema, self.schema)

    def convert(self):
        self.validate()
        return importer.convert(self.data, 'wi', self.local, self.remote)

    def test_shared_and_per_port(self):
        services = self.convert()
        shared = services['app-shared']['monitoring']
        per_port = services['app-per-port']['portgroups']['portgroup001']['monitoring_by_port']
        self.assertNotIn('mode', shared)
        self.assertEqual(len(shared['monitors']), 3)
        self.assertEqual(set(per_port), {'443', '8443'})
        self.assertEqual(len(per_port['8443']['monitors']), 1)

    def test_normalization_does_not_mutate_input(self):
        monitor = self.data['services']['app-shared']['monitoring']['monitors']['http_status']
        for key in ['interval_seconds', 'timeout_seconds', 'retries']:
            monitor.pop(key)
        monitor['response_codes'] = [204, 200]
        monitor['headers'] = {'X-Test': 'ok', 'Host': 'app.example.org'}
        before = copy.deepcopy(self.data)
        result = self.convert()['app-shared']['monitoring']['monitors']['http_status']
        self.assertEqual(result['response_codes'], [200, 204])
        self.assertEqual(result['headers'], {'host': 'app.example.org', 'x-test': 'ok'})
        self.assertEqual(result['interval_seconds'], 5)
        self.assertEqual(result['timeout_seconds'], 3)
        self.assertEqual(self.data, before)

    def test_schema_rejects_incompatible_monitor_parameters(self):
        for key, value in [('type', 'SMTP'), ('secure', True), ('send', 'GET /'),
                           ('http_request', 'GET /'), ('interval_seconds', 0),
                           ('retries', True), ('destination_port', 65536)]:
            with self.subTest(key=key):
                data = copy.deepcopy(self.data)
                data['services']['app-shared']['monitoring']['monitors']['tcp_connect'][key] = value
                with self.assertRaises(ValueError):
                    self.validate(data)

    def test_schema_rejects_old_mode_and_requires_monitor_fields(self):
        invalid = [
            {'monitors': {}},
            {'mode': 'per_port', 'ports': {}},
            {'mode': 'shared', 'monitors': {'tcp': {'type': 'TCP'}}, 'ports': {}},
            {'monitors': {'http': {'type': 'HTTP', 'http_request': 'GET /'}}},
            {'monitors': {'ecv': {'type': 'HTTP-ECV', 'send': 'GET /'}}},
        ]
        for monitoring in invalid:
            with self.subTest(monitoring=monitoring):
                data = copy.deepcopy(self.data)
                data['services']['app-shared']['monitoring'] = monitoring
                with self.assertRaises(ValueError):
                    self.validate(data)

    def test_missing_and_extra_port_rejected(self):
        for port in ['443', '9999']:
            with self.subTest(port=port):
                data = copy.deepcopy(self.data)
                ports = data['services']['app-per-port']['portgroups']['portgroup001']['monitoring_by_port']
                if port in ports:
                    del ports[port]
                else:
                    ports[port] = copy.deepcopy(ports['443'])
                with self.assertRaisesRegex(ValueError, 'Portzuordnung'):
                    importer.convert(data, 'wi', self.local, self.remote)

    def test_timeout_defaults_and_duplicate_headers(self):
        monitor = self.data['services']['app-shared']['monitoring']['monitors']['http_status']
        monitor['timeout_seconds'] = monitor['interval_seconds']
        with self.assertRaisesRegex(ValueError, 'timeout_seconds'):
            self.convert()
        monitor['timeout_seconds'] = 3
        monitor['headers'] = {'Host': 'a', 'host': 'b'}
        with self.assertRaisesRegex(ValueError, 'doppelt'):
            self.convert()
        monitor['headers'] = {'Host': 'a\r\nOther: b'}
        with self.assertRaises(ValueError):
            self.validate()

    def test_ports_are_canonical_and_bounded(self):
        for port in ['0', '01', '65536', 'wrong']:
            data = copy.deepcopy(self.data)
            data['services']['app-per-port']['portgroups']['portgroup001']['monitoring_by_port'][port] = {'monitors': {'tcp': {'type': 'TCP'}}}
            with self.subTest(port=port), self.assertRaises(ValueError):
                self.validate(data)

    def test_default_and_override_are_preserved_without_merging(self):
        service = self.data['services']['app-shared']
        service['monitoring']['success_policy'] = 'any'
        group = service['portgroups']['portgroup001']
        group['monitoring_by_port'] = {
            '443': {'success_policy': 'any', 'monitors': {'only_http': {
                'type': 'HTTP', 'http_request': 'GET /override', 'response_codes': [200]}}}}
        result = self.convert()['app-shared']
        self.assertEqual(len(result['monitoring']['monitors']), 3)
        overrides = result['portgroups']['portgroup001']['monitoring_by_port']
        self.assertEqual(set(overrides), {'443'})
        self.assertEqual(set(overrides['443']['monitors']), {'only_http'})
        self.assertEqual(overrides['443']['success_policy'], 'any')
        del group['monitoring_by_port']['443']['success_policy']
        result = self.convert()['app-shared']
        self.assertEqual(result['monitoring']['success_policy'], 'any')
        self.assertEqual(result['portgroups']['portgroup001']['monitoring_by_port']['443']['success_policy'], 'all')

    def test_empty_override_is_rejected_but_empty_map_inherits(self):
        group = self.data['services']['app-shared']['portgroups']['portgroup001']
        group['monitoring_by_port'] = {}
        self.convert()
        group['monitoring_by_port'] = {'443': {'monitors': {}}}
        with self.assertRaises(ValueError):
            self.validate()

    def test_port_override_must_belong_to_its_group(self):
        service = self.data['services']['app-shared']
        group = service['portgroups']['portgroup001']
        group['ports'] = [443]
        other = copy.deepcopy(group)
        other['ports'] = [8443]
        service['portgroups']['portgroup002'] = other
        group['monitoring_by_port'] = {'8443': {'monitors': {'tcp': {'type': 'TCP'}}}}
        with self.assertRaisesRegex(ValueError, 'fremde Ports'):
            self.convert()

    def test_missing_default_requires_coverage_across_all_groups(self):
        service = self.data['services']['app-per-port']
        other = copy.deepcopy(service['portgroups']['portgroup001'])
        other['ports'] = [9443]
        other.pop('monitoring_by_port')
        service['portgroups']['portgroup002'] = other
        with self.assertRaisesRegex(ValueError, 'Portzuordnung'):
            self.convert()

    def test_existing_reference_is_preserved_without_defaults(self):
        binding = self.data['services']['app-shared']['monitoring']
        reference = {'existing_monitor': 'mon_xy'}
        binding['monitors']['existing_check'] = reference
        before = copy.deepcopy(self.data)
        result = self.convert()['app-shared']['monitoring']
        self.assertEqual(result['monitors']['existing_check'], reference)
        self.assertEqual(self.data, before)
        self.assertIn('"existing_monitor" = "mon_xy"', importer.hcl(result))

    def test_existing_reference_in_port_override(self):
        group = self.data['services']['app-shared']['portgroups']['portgroup001']
        group['monitoring_by_port'] = {'443': {'monitors': {'check': {'existing_monitor': 'mon_xy'}}}}
        result = self.convert()['app-shared']
        self.assertEqual(result['portgroups']['portgroup001']['monitoring_by_port']['443']['monitors']['check'], {'existing_monitor': 'mon_xy'})

    def test_existing_reference_cannot_include_definition_parameters(self):
        for key, value in [('type', 'TCP'), ('interval_seconds', 5), ('secure', False), ('headers', {}), ('response_codes', [])]:
            data = copy.deepcopy(self.data)
            data['services']['app-shared']['monitoring']['monitors']['ref'] = {'existing_monitor': 'mon_xy', key: value}
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.validate(data)
        for name in ['', 'bad name', False, 'x' * 128]:
            data = copy.deepcopy(self.data)
            data['services']['app-shared']['monitoring']['monitors']['ref'] = {'existing_monitor': name}
            with self.subTest(name=name), self.assertRaises(ValueError):
                self.validate(data)

    def test_import_dry_run_and_write_preserve_other_blocks(self):
        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory) / 'terraform.tfvars'
            original = '# keep\nnetprofile_name = "keep"\ncs_services = {}\nlb_services = {}\n'
            target.write_text(original)
            args = [str(self.example), '--site', 'wi', '--local-ip', str(self.local),
                    '--remote-ip', str(self.remote), '--output', str(target)]
            with contextlib.redirect_stdout(io.StringIO()) as output:
                self.assertEqual(importer.main(args + ['--dry-run']), 0)
            self.assertIn('"monitoring"', output.getvalue())
            self.assertEqual(target.read_text(), original)
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(importer.main(args), 0)
            self.assertIn('"secure" = true', target.read_text())
            self.assertIn('"timeout_seconds" = 3', target.read_text())
            self.assertIn('netprofile_name = "keep"', target.read_text())
            self.assertIn('lb_services = {}', target.read_text())
            self.assertEqual(len(list(Path(directory).glob('*.bak'))), 1)


if __name__ == '__main__':
    unittest.main()
