import hashlib
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def run(command):
    return subprocess.run(command, cwd=ROOT, text=True, capture_output=True, check=False)


def main():
    package = run(["bash", str(ROOT / "package.sh"), "--output", str(ROOT / "src")])
    assert package.returncode != 0
    assert "inside the source tree" in package.stderr

    with tempfile.TemporaryDirectory(prefix="selenite-distribution-test-") as directory:
        alias = Path(directory) / "repository"
        alias.symlink_to(ROOT, target_is_directory=True)
        through_symlink = run([
            "bash",
            str(ROOT / "package.sh"),
            "--output",
            str(alias / "src"),
        ])
        assert through_symlink.returncode != 0
        assert "inside the source tree" in through_symlink.stderr

        archive = Path(directory) / "inert.tar.gz"
        archive.write_bytes(b"not an archive")
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        Path(f"{archive}.sha256").write_text(f"{digest}  {archive}\n")
        destination = ROOT / "target" / "unsafe-distribution-test"
        distribution = run([
            "bash",
            str(ROOT / "distribute.sh"),
            "--archive",
            str(archive),
            "--destination",
            str(destination),
            "--dry-run",
        ])
        assert distribution.returncode != 0
        assert "unsafe installation destination" in distribution.stderr
        assert not destination.exists()

        unsigned_archive = Path(directory) / "unsigned.tar.gz"
        unsigned_archive.write_bytes(b"not an archive")
        unsigned_destination = Path(directory) / "unsigned-install"
        unsigned = run([
            "bash",
            str(ROOT / "distribute.sh"),
            "--archive",
            str(unsigned_archive),
            "--destination",
            str(unsigned_destination),
            "--dry-run",
        ])
        assert unsigned.returncode != 0
        assert "checksum" in unsigned.stderr.lower()
        assert not unsigned_destination.exists()

    print("PASS: packaging refuses source-tree output and distribution destinations")


if __name__ == "__main__":
    main()
