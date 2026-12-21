"""Local Tinify request and error handling tests, without network or real keys."""

import importlib.util
import io
import json
import unittest
import urllib.error
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import MagicMock, patch

SCRIPT = Path(__file__).with_name("compress.py")
SPEC = importlib.util.spec_from_file_location("compress", SCRIPT)
compress = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(compress)
OUTPUT_URL = f"{compress.API_BASE}/output/fixture"


def make_response(content=b"image", location=OUTPUT_URL):
    response = MagicMock()
    response.__enter__.return_value = response
    response.headers = {"Location": location, "Compression-Count": "5"}
    response.read.return_value = content
    return response


class TestCompression(unittest.TestCase):
    def setUp(self):
        request = patch.object(compress.urllib.request, "urlopen")
        self.open_request = request.start()
        self.addCleanup(request.stop)

    def test_transparent_jpeg_uses_transform(self):
        self.open_request.return_value = make_response()
        compress.download_output(OUTPUT_URL, "fixture", "jpeg", True)
        request = self.open_request.call_args.args[0]
        self.assertEqual(json.loads(request.data), {
            "convert": {"type": "image/jpeg"}, "transform": {"background": "#ffffff"}
        })

    def test_no_conversion_preserves_get(self):
        self.open_request.return_value = make_response()
        self.assertEqual(compress.download_output(OUTPUT_URL, "fixture"), b"image")
        self.assertEqual(self.open_request.call_args.args[0].get_method(), "GET")

    def test_rejects_html_error_page(self):
        response = make_response(b"<html>error</html>")
        response.headers["Content-Type"] = "text/html"
        self.open_request.return_value = response
        with self.assertRaises(SystemExit):
            compress.download_output(OUTPUT_URL, "fixture")

    def test_refuses_unknown_output_destination(self):
        self.open_request.return_value = make_response(location="https://fixture.invalid/output/id")
        with redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            compress.compress_image("https://fixture.invalid/source.jpg", "fixture")
        self.assertEqual(self.open_request.call_count, 1)

    def test_http_failure_does_not_print_url_or_body(self):
        sensitive = "private-fixture"
        url = f"https://fixture.invalid/source.jpg?x={sensitive}"
        error = urllib.error.HTTPError(OUTPUT_URL, 401, "test", {}, io.BytesIO(sensitive.encode()))
        self.open_request.side_effect = error
        output = io.StringIO()
        with patch.object(compress, "resolve_api_key", return_value="fixture"):
            with patch("sys.argv", ["compress.py", url]), redirect_stderr(output), redirect_stdout(output):
                with self.assertRaises(SystemExit) as exit_result:
                    compress.main()
        reported = output.getvalue() + str(exit_result.exception)
        self.assertIn("401", reported)
        self.assertNotIn(sensitive, reported)

    def test_successful_local_compression_keeps_original(self):
        self.open_request.side_effect = [make_response(), make_response(b"smaller")]
        with TemporaryDirectory() as temp, patch.object(compress, "resolve_api_key", return_value="fixture"):
            path = Path(temp) / "source.png"
            path.write_bytes(b"larger original")
            with patch("sys.argv", ["compress.py", str(path)]), redirect_stdout(io.StringIO()):
                compress.main()
            self.assertEqual(path.read_bytes(), b"larger original")
            self.assertEqual((path.parent / "source_compressed.png").read_bytes(), b"smaller")
        first, second = [call.args[0] for call in self.open_request.call_args_list]
        self.assertEqual(first.data, b"larger original")
        self.assertEqual(second.get_method(), "GET")
        self.assertTrue(first.has_header("Authorization"))
        self.assertNotIn("Authorization", first.headers)

    def test_empty_result_preserves_existing_file(self):
        self.open_request.side_effect = [make_response(), make_response(b"")]
        with TemporaryDirectory() as temp, patch.object(compress, "resolve_api_key", return_value="fixture"):
            path = Path(temp) / "example.png"
            path.write_bytes(b"original")
            with patch("sys.argv", ["compress.py", str(path), str(path)]):
                with redirect_stderr(io.StringIO()), redirect_stdout(io.StringIO()), self.assertRaises(SystemExit):
                    compress.main()
            self.assertEqual(path.read_bytes(), b"original")


if __name__ == "__main__":
    unittest.main()
