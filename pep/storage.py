"""
Where files live: uploaded clips and debug overlay videos.

Two backends behind one small interface:
  LocalStorage  a folder on disk. Fine on your laptop; useless on Render,
                whose disks are wiped on every deploy ("ephemeral filesystem").
  S3Storage     any S3-compatible object store. We use Cloudflare R2: same
                API as Amazon S3 (so boto3 works unchanged), and no fees for
                downloading ("egress"), which matters when every clip is
                downloaded by a GPU worker and streamed to scouts.

PRESIGNED URLS: instead of proxying video bytes through our API, we hand out
a link that works for a limited time and is signed with our secret key. The
browser (or Gemini, or the worker) fetches straight from R2. Cheaper,
faster, and the bucket stays private.
"""

from __future__ import annotations

import hashlib
import hmac
import shutil
import time
from functools import cache
from pathlib import Path
from typing import Protocol

from .config import settings

# Links to media other people can see (Pitchside posts, a shared player card)
# last five minutes (UX spec v1.1, D2). A presigned link can't be taken back
# once handed out, so the shorter it lives, the sooner a revoked permission
# also closes the media. Shared-card media goes one step further: it's served
# through a Tracka route that re-checks the permission on every request and
# only then hands out a fresh five-minute link (card.py, `card_media`).
SHARED_LINK_SECONDS = 300


class Storage(Protocol):
    def put(self, key: str, src: Path, content_type: str = "video/mp4") -> None: ...
    def fetch(self, key: str, dest: Path) -> Path: ...
    def url(self, key: str, expires_s: int = 3600) -> str: ...
    def delete(self, key: str) -> None: ...


class LocalStorage:
    def __init__(self, root: Path) -> None:
        self.root = root
        root.mkdir(parents=True, exist_ok=True)

    def _path(self, key: str) -> Path:
        p = (self.root / key).resolve()
        if self.root.resolve() not in p.parents:  # never let a key like "../../etc/passwd" escape the folder
            raise ValueError("bad key")
        return p

    def put(self, key: str, src: Path, content_type: str = "video/mp4") -> None:
        dest = self._path(key)
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dest)

    def fetch(self, key: str, dest: Path) -> Path:
        shutil.copyfile(self._path(key), dest)
        return dest

    def url(self, key: str, expires_s: int = 3600) -> str:
        """A presigned link, local edition: /files/<key>?exp=..&sig=.. (see verify_local)."""
        exp = int(time.time()) + expires_s
        return f"/files/{key}?exp={exp}&sig={_sign(key, exp)}"

    def delete(self, key: str) -> None:
        self._path(key).unlink(missing_ok=True)

    def local_path(self, key: str) -> Path:
        return self._path(key)


class S3Storage:
    def __init__(self) -> None:
        import boto3
        from botocore.config import Config

        s = settings()
        self.bucket = s.s3_bucket
        # CHECKSUMS: since boto3 1.36, every upload adds new CRC checksum
        # headers by default ("integrity protection"). Some S3-compatible
        # stores, Cloudflare R2 among them for a while, reject those headers,
        # so every upload failed with a 500. "when_required" sends them only
        # when the API demands it, which works with Amazon S3 and R2 alike.
        self.client = boto3.client(
            "s3",
            endpoint_url=s.s3_endpoint or None,
            aws_access_key_id=s.s3_access_key,
            aws_secret_access_key=s.s3_secret_key,
            region_name=s.s3_region,
            config=Config(
                request_checksum_calculation="when_required",
                response_checksum_validation="when_required",
                retries={"max_attempts": 3, "mode": "standard"},
            ),
        )

    def put(self, key: str, src: Path, content_type: str = "video/mp4") -> None:
        # upload_file switches to multipart upload for big files automatically
        self.client.upload_file(str(src), self.bucket, key, ExtraArgs={"ContentType": content_type})

    def fetch(self, key: str, dest: Path) -> Path:
        self.client.download_file(self.bucket, key, str(dest))
        return dest

    def url(self, key: str, expires_s: int = 3600) -> str:
        return self.client.generate_presigned_url(
            "get_object", Params={"Bucket": self.bucket, "Key": key}, ExpiresIn=expires_s
        )

    def delete(self, key: str) -> None:
        self.client.delete_object(Bucket=self.bucket, Key=key)


def _sign(key: str, exp: int) -> str:
    return hmac.new(settings().jwt_secret.encode(), f"{key}|{exp}".encode(), hashlib.sha256).hexdigest()[:32]


def verify_local(key: str, exp: int, sig: str) -> bool:
    """True if a LocalStorage link is genuine and not expired. compare_digest takes the
    same time whether the first or last character differs, so attackers learn nothing
    from timing (a "timing attack")."""
    return exp >= time.time() and hmac.compare_digest(_sign(key, exp), sig)


class StorageDown(Exception):
    """Saving a file failed. The routes turn this into a clear 503 instead of
    a bare 500, and the log says why (SRE: errors should say what to fix)."""


def save(key: str, src: Path, content_type: str) -> None:
    """storage().put, but any failure becomes StorageDown with the cause logged."""
    import logging

    try:
        storage().put(key, src, content_type)
    except Exception as exc:
        logging.getLogger("pep.storage").exception("storage put failed for %s", key)
        raise StorageDown(type(exc).__name__) from exc


def check() -> str | None:
    """Write and delete a tiny file. None when storage works, else the error's name
    (never the message: it can hold the bucket address)."""
    import tempfile

    key = "health/check.txt"
    try:
        with tempfile.NamedTemporaryFile(suffix=".txt") as tmp:
            tmp.write(b"ok")
            tmp.flush()
            storage().put(key, Path(tmp.name), "text/plain")
        storage().delete(key)
    except Exception as exc:
        return type(exc).__name__
    return None


@cache
def storage() -> Storage:
    s = settings()
    return S3Storage() if s.storage == "s3" else LocalStorage(s.storage_dir)
