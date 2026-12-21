#!/usr/bin/env python3
"""Compress selected images using Tinify. Run with --help for arguments."""

import argparse
import base64
import http.client
import os
import sys
import urllib.request
import urllib.error
import json
import subprocess
import tempfile
from pathlib import Path
from typing import Optional

SUPPORTED_FORMATS = {".avif", ".webp", ".jpg", ".jpeg", ".png"}
SUPPORTED_CONVERT_FORMATS = {"avif", "webp", "jpeg", "png"}
# Formats that may contain transparency; explicit background needed when converting to JPEG
POTENTIALLY_TRANSPARENT = {".png", ".webp", ".avif"}
API_BASE = "https://api.tinify.com"
REQUEST_TIMEOUT = 30  # seconds
API_KEY_ENV_NAME = "TINIFY_API_KEY"
API_KEY_CONFIG_PATH = Path.home() / ".config" / "tinify" / "token"


def find_project_root() -> Path:
    """Return git root when available, otherwise the current working directory."""
    try:
        result = subprocess.run(
            ["git", "rev-parse", "--show-toplevel"],
            check=False,
            capture_output=True,
            text=True,
        )
    except OSError:
        return Path.cwd()

    if result.returncode != 0:
        return Path.cwd()

    git_root = result.stdout.strip()
    return Path(git_root) if git_root else Path.cwd()


def read_env_file_value(env_file: Path, key: str) -> Optional[str]:
    """Read a simple KEY=value entry from an env file."""
    if not env_file.is_file():
        return None

    try:
        with env_file.open("r", encoding="utf-8") as file:
            for line in file:
                stripped = line.strip()
                if not stripped or stripped.startswith("#") or "=" not in stripped:
                    continue
                env_key, env_value = stripped.split("=", 1)
                if env_key != key:
                    continue
                return env_value.strip().strip('"').strip("'")
    except OSError:
        return None

    return None


def read_token_file(token_file: Path) -> Optional[str]:
    """Read a token from a dedicated config file."""
    if not token_file.is_file():
        return None

    try:
        token = token_file.read_text(encoding="utf-8").strip()
    except OSError:
        return None

    return token or None


def resolve_api_key(cli_api_key: Optional[str]) -> Optional[str]:
    """Resolve Tinify API key using figma-export-compatible precedence."""
    api_key = os.environ.get(API_KEY_ENV_NAME)
    if api_key:
        return api_key

    project_root = find_project_root()
    api_key = read_env_file_value(project_root / ".env", API_KEY_ENV_NAME)
    if api_key:
        return api_key

    api_key = read_token_file(API_KEY_CONFIG_PATH)
    if api_key:
        return api_key

    return cli_api_key


def build_auth_header(api_key: str) -> str:
    credentials = base64.b64encode(f"api:{api_key}".encode()).decode()
    return f"Basic {credentials}"


def send_request(request, api_key: str):
    # Authentication belongs only on the original Tinify request, never on redirects.
    request.add_unredirected_header("Authorization", build_auth_header(api_key))
    try:
        return urllib.request.urlopen(request, timeout=REQUEST_TIMEOUT)
    except urllib.error.HTTPError as error:
        # Service error bodies may echo a private source URL.
        error.close()
        sys.exit(f"Tinify request failed (HTTP {error.code})")
    except (http.client.HTTPException, OSError):
        sys.exit("Tinify network request failed")


def compress_image(source: str, api_key: str) -> tuple[str, int]:
    """Upload the source and accept output locations only on the API origin."""
    if source.startswith(("http://", "https://")):
        data = json.dumps({"source": {"url": source}}).encode()
        mime_type = "application/json"
    else:
        try:
            data = Path(source).read_bytes()
        except OSError:
            sys.exit("Cannot read input image")
        if not data:
            sys.exit("Input image is empty")
        mime_type = "application/octet-stream"

    request = urllib.request.Request(
        f"{API_BASE}/shrink", data=data, headers={"Content-Type": mime_type}
    )
    with send_request(request, api_key) as response:
        location = response.headers.get("Location", "")
        if not location.startswith(f"{API_BASE}/output/"):
            sys.exit("Missing or invalid Tinify output location")
        try:
            count = int(response.headers.get("Compression-Count", 0))
        except ValueError:
            sys.exit("Invalid Tinify compression count")
        return location, count


def download_output(
    output_url: str,
    api_key: str,
    convert_format: Optional[str] = None,
    with_background: bool = False,
) -> bytes:
    """Download the output. A transparent-to-JPEG conversion needs a separate transform."""
    if not output_url.startswith(f"{API_BASE}/output/"):
        sys.exit("Invalid Tinify output location")
    request = urllib.request.Request(output_url)
    if convert_format:
        options = {"convert": {"type": f"image/{convert_format}"}}
        if with_background:
            options["transform"] = {"background": "#ffffff"}
        request.data = json.dumps(options).encode()
        request.add_header("Content-Type", "application/json")
    try:
        with send_request(request, api_key) as response:
            content_type = response.headers.get("Content-Type", "").lower().split(";", 1)[0]
            if content_type and not content_type.startswith("image/") and content_type != "application/octet-stream":
                sys.exit("Unexpected Tinify output type")
            data = response.read()
    except (http.client.HTTPException, OSError):
        sys.exit("Tinify download failed")
    if not data:
        sys.exit("Empty Tinify output")
    return data


def resolve_output_path(
    input_path: str,
    output_arg: Optional[str],
    convert_format: Optional[str],
) -> str:
    """Determine output file path."""
    if output_arg:
        return output_arg

    is_url = input_path.startswith("http://") or input_path.startswith("https://")
    if is_url:
        # Derive filename from the URL's last path segment (strip query string and fragment first)
        url_path = input_path.split("?")[0].split("#")[0].rstrip("/")
        filename = url_path.split("/")[-1]
        original_ext = Path(filename).suffix.lower()
        stem = Path(filename).stem or "image"
        if convert_format:
            ext = ".jpg" if convert_format == "jpeg" else f".{convert_format}"
        else:
            ext = original_ext or ".png"
        return f"{stem}_compressed{ext}"

    p = Path(input_path)
    if convert_format:
        ext = ".jpg" if convert_format == "jpeg" else f".{convert_format}"
    else:
        ext = p.suffix.lower() or ".png"

    return str(p.parent / f"{p.stem}_compressed{ext}")


def needs_background_fill(
    input_path: str,
    convert_format: Optional[str],
    is_url: bool,
) -> bool:
    """Return True when converting a potentially-transparent format to JPEG."""
    if convert_format != "jpeg":
        return False
    if is_url:
        # Can't reliably detect source format from URL; always supply background for safety
        return True
    return Path(input_path).suffix.lower() in POTENTIALLY_TRANSPARENT


def save_image(output: Path, data: bytes) -> None:
    """Preserve an existing original if writing the replacement fails."""
    if output.is_symlink():
        sys.exit("Refusing symlink output")
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(dir=output.parent, delete=False) as stream:
            temporary = Path(stream.name)
            stream.write(data)
        if output.exists():
            temporary.chmod(output.stat().st_mode & 0o777)
        temporary.replace(output)
    except OSError:
        sys.exit("Could not save Tinify output")
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def parse_arguments():
    parser = argparse.ArgumentParser(description="Compress images via Tinify API")
    parser.add_argument("input", help="Image file path or URL")
    parser.add_argument("output", nargs="?", help="Output file path")
    parser.add_argument("--api-key", help="Tinify API key (compatibility fallback only)")
    parser.add_argument("--format", choices=sorted(SUPPORTED_CONVERT_FORMATS), help="Target format")
    return parser.parse_args()


def main():
    args = parse_arguments()
    api_key = resolve_api_key(args.api_key)
    if not api_key:
        sys.exit("TINIFY_API_KEY missing. Set via environment, project .env or ~/.config/tinify/token.")

    is_url = args.input.startswith(("http://", "https://"))
    input_size = None
    if not is_url:
        source = Path(args.input)
        if source.suffix.lower() not in SUPPORTED_FORMATS:
            sys.exit(f"Unsupported format. Expected one of {', '.join(sorted(SUPPORTED_FORMATS))}")
        if not source.is_file():
            sys.exit("Input image not found")
        try:
            input_size = source.stat().st_size
        except OSError:
            sys.exit("Cannot inspect input image")
    output = Path(resolve_output_path(args.input, args.output, args.format))
    if output.is_symlink() or output.is_dir() or not output.parent.is_dir():
        sys.exit("Invalid output path")

    with_bg = needs_background_fill(args.input, args.format, is_url)
    if with_bg:
        print("Converting to JPEG with white background (#ffffff).", file=sys.stderr)
    output_url, compression_count = compress_image(args.input, api_key)
    image_data = download_output(output_url, api_key, args.format, with_background=with_bg)
    save_image(output, image_data)
    print(f"Compression count this month: {compression_count}")
    print(f"Saved to: {output}" if not is_url else "Saved compressed image")
    if input_size:
        reduction = (1 - len(image_data) / input_size) * 100
        print(f"Size: {input_size:,} → {len(image_data):,} bytes ({reduction:.1f}% reduction)")
    else:
        print(f"Size: {len(image_data):,} bytes")


if __name__ == "__main__":
    main()
