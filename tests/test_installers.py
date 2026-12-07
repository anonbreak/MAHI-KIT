"""Installer regressions: mocked package/vendor calls, workspace-only homes.

Run: python -m unittest discover -s tests -p test_installers.py -v
Each fixture under tests/.installer-runs is deleted when its case finishes; set
MAHI_KEEP_TEST_RUNS=1 to retain them for inspecting backup evidence.
No test invokes a real installer, npm install, or network request.
"""
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
PS = shutil.which("powershell")
BASH = r"C:\Program Files\Git\bin\bash.exe" if os.name == "nt" else shutil.which("bash")


def ps_string(value):
    return "'" + str(value).replace("'", "''") + "'"


def sh_string(value):
    return "'" + str(value).replace("'", "'\"'\"'") + "'"


def posix(path):
    text = str(path).replace("\\", "/")
    return "/" + text[0].lower() + text[2:] if os.name == "nt" else text


class InstallerTests(unittest.TestCase):
    def setUp(self):
        runs = ROOT / "tests" / ".installer-runs"
        runs.mkdir(exist_ok=True)
        self.work = Path(tempfile.mkdtemp(prefix="installer space ' quote ", dir=runs))
        self.kit = self.work / "kit with spaces"
        shutil.copytree(ROOT / "lib", self.kit / "lib")
        self.home = self.work / "isolated home"
        self.env = dict(os.environ, MAHI_OPENCODE_HOME=str(self.home), PYTHONIOENCODING="utf-8")

    def tearDown(self):
        if os.environ.get("MAHI_KEEP_TEST_RUNS") == "1":
            return
        # Windows marks some of the backed-up files read-only; clear that before the wipe
        # so a retained fixture never survives the run that made it.
        for item in self.work.rglob("*"):
            if item.is_file() and not item.stat().st_mode & stat.S_IWRITE:
                item.chmod(item.stat().st_mode | stat.S_IWRITE)
        shutil.rmtree(self.work, ignore_errors=True)

    def run_script(self, language, body, success=True, env=None):
        file = self.work / ("case." + language)
        file.write_text(body, encoding="utf-8")
        if language == "ps1":
            if not PS:
                self.skipTest("Windows PowerShell unavailable")
            args = [PS, "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "RemoteSigned", "-File", str(file)]
        else:
            if not BASH or not Path(BASH).exists():
                self.skipTest("bash unavailable")
            args = [BASH, posix(file)]
        result = subprocess.run(args, env=env or self.env, capture_output=True,
                                encoding="utf-8", errors="replace", timeout=40)
        if success:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result

    def ps_common(self):
        return ". " + ps_string(self.kit / "lib" / "mahi-common.ps1") + "\n"

    def ps_functions(self):
        # Load only declarations: this also safely tests legacy ensure scripts
        # whose top-level body would otherwise install software on the host.
        return self.ps_common() + """
$tokens = $null; $errors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile(FILE, [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw ($errors | Out-String) }
foreach ($statement in $ast.EndBlock.Statements) {
    if ($statement -is [Management.Automation.Language.FunctionDefinitionAst]) {
        . ([scriptblock]::Create($statement.Extent.Text))
    }
}
""".replace("FILE", ps_string(self.kit / "lib" / "ensure-runtimes.ps1"))

    def sh_common(self):
        return ". " + sh_string(posix(self.kit / "lib" / "mahi-common.sh")) + "\n"

    def test_ps_native_missing_command_cannot_reuse_last_success(self):
        self.run_script("ps1", self.ps_common() + """
$global:LASTEXITCODE = 0
$rc = Invoke-Quiet 'mahi-command-that-does-not-exist-123'
if ($rc -eq 0 -or $null -eq $rc) { throw 'missing command reported success' }
if ($ErrorActionPreference -ne 'Stop') { throw 'preference not restored' }
""")

    def test_ps_native_stderr_and_space_arguments(self):
        child = self.work / "native fixture.py"
        child.write_text("import sys\nprint('warning', file=sys.stderr)\nassert sys.argv[1:] == ['space argument', \"single'quote\"]\nsys.exit(7)\n")
        self.run_script("ps1", self.ps_common() + f"""
$rc = Invoke-Quiet {ps_string(sys.executable)} @({ps_string(child)}, 'space argument', "single'quote")
if ($rc -ne 7) {{ throw "wrong native rc $rc" }}
if ($ErrorActionPreference -ne 'Stop') {{ throw 'preference leaked' }}
""")

    def test_ps_failed_vendor_exit_is_failure(self):
        self.run_script("ps1", self.ps_functions() + """
function Get-RuntimeArchitecture { 'x64' }
function Invoke-WebRequest { }
function Get-AuthenticodeSignature { [pscustomobject]@{Status='Valid'} }
function Start-Process { [pscustomobject]@{ExitCode=1603} }
function Remove-Item { }
if (Install-PythonMsi) { throw 'Python installer failure was ignored' }
if (Install-NodeMsi) { throw 'Node installer failure was ignored' }
""")

    def test_ps_ensure_rechecks_and_rejects_failed_installers(self):
        self.run_script("ps1", self.ps_functions() + """
function Add-MachinePath { }
function Test-Python { $false }
function Test-Node { $false }
function Install-RuntimeWinget { $false }
function Install-PythonMsi { $false }
function Install-NodeMsi { $false }
if (Ensure-Runtimes) { throw 'missing runtimes accepted' }
function Install-PythonMsi { $true }
function Install-NodeMsi { $true }
if (Ensure-Runtimes) { throw 'installer success without runtime accepted' }
""")

    def test_ps_preexisting_runtime_never_installs(self):
        self.run_script("ps1", self.ps_functions() + """
function Add-MachinePath { }
function Test-Python { $true }
function Test-Node { $true }
function Install-RuntimeWinget { throw 'unexpected installation' }
function Install-PythonMsi { throw 'unexpected installation' }
function Install-NodeMsi { throw 'unexpected installation' }
if (-not (Ensure-Runtimes)) { throw 'preexisting runtime rejected' }
""")

    def test_sh_python_rejects_old_and_accepts_new_major(self):
        self.run_script("sh", self.sh_common() + """
python3() { printf '3.10.9\n'; }
python() { printf '3.9.9\n'; }
if find_python; then echo 'old Python accepted'; exit 1; fi
python3() { printf '4.0.0\n'; }
find_python >/dev/null || exit 2
""")

    def test_ps_python_probe_stderr_exit_and_fallback(self):
        good = self.work / "good.cmd"
        bad = self.work / "bad.cmd"
        good.write_text("@echo off\necho notice 1>&2\necho 3.12.1\nexit /b 0\n")
        bad.write_text("@echo off\necho 3.12.1\nexit /b 9\n")
        self.run_script("ps1", self.ps_functions() + f"""
function Get-Command {{
    param($Name)
    if ($Name -eq 'python') {{ [pscustomobject]@{{Source={ps_string(bad)}}} }}
    if ($Name -eq 'python3') {{ [pscustomobject]@{{Source={ps_string(good)}}} }}
}}
if (-not (Test-Python)) {{ throw 'valid fallback rejected' }}
function Get-Command {{ [pscustomobject]@{{Source={ps_string(bad)}}} }}
if (Test-Python) {{ throw 'nonzero version probe accepted' }}
if ($ErrorActionPreference -ne 'Stop') {{ throw 'preference leaked' }}
""")

    def test_ps_store_alias_is_not_executed(self):
        self.run_script("ps1", self.ps_functions() + """
function Get-Command { [pscustomobject]@{Source='C:\\Users\\fixture\\AppData\\Local\\Microsoft\\WindowsApps\\python.exe'} }
if (Test-Python) { throw 'store alias accepted' }
""")

    def test_bootstrap_exit_codes(self):
        tools = self.kit / 'tools'
        tools.mkdir()
        for prepare, doctor, expected in [(7, 0, 7), (0, 9, 9), (0, 0, 0)]:
            (tools / 'mcp_pack.py').write_text(f'import sys\nprint("prepare warning", file=sys.stderr)\nsys.exit({prepare})\n')
            (tools / 'mcp_doctor.py').write_text(f'import sys\nprint("doctor warning", file=sys.stderr)\nsys.exit({doctor})\n')
            for language in ('ps1', 'sh'):
                with self.subTest(language=language, prepare=prepare, doctor=doctor):
                    path = self.kit / 'lib' / ('bootstrap.' + language)
                    # install.ps1 launches bootstrap as its own process (powershell -File),
                    # where `exit N` is the process code. The & call operator keeps that code
                    # in $LASTEXITCODE at the caller instead, so the harness reads it to model
                    # the same contract.
                    body = ('& ' + ps_string(path) + '; exit $LASTEXITCODE'
                            if language == 'ps1' else 'bash ' + sh_string(posix(path)))
                    result = self.run_script(language, body, success=False)
                    self.assertEqual(result.returncode, expected, result.stdout + result.stderr)

    def test_sh_node_nonzero_version_is_rejected(self):
        self.run_script('sh', self.sh_common() + """
node() { printf 'v22.0.0\\n'; return 7; }
if find_node; then exit 1; fi
node() { printf 'v22.0.0\\n' >&2; return 0; }
if find_node; then exit 2; fi
node() { printf 'v22.0.0\\n'; }
find_node >/dev/null || exit 3
""")

    def test_skills_twins_share_precedence_count_and_preserve_backup(self):
        for relative, content in [("skills/lane/Same/SKILL.md", "primary"),
                                  ("curated-skills/same/SKILL.md", "duplicate"),
                                  ("mcp-skills/other/SKILL.md", "extra")]:
            path = self.kit / "forge" / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
        for language in ("ps1", "sh"):
            with self.subTest(language=language):
                home = self.work / (language + " home")
                (home / "skills" / "user").mkdir(parents=True)
                (home / "skills" / "user" / "SKILL.md").write_text("original")
                env = dict(self.env, MAHI_OPENCODE_HOME=str(home))
                if language == "ps1":
                    body = self.ps_common() + f"""
$n = Install-Skills {ps_string(self.kit)} {ps_string(home / 'skills')} {ps_string(home / 'backup')}
if ($n -ne 2) {{ throw "wrong unique count $n" }}
"""
                else:
                    body = self.sh_common() + f"""
install_skills {sh_string(posix(self.kit))} {sh_string(posix(home / 'skills'))} {sh_string(posix(home / 'backup'))} || exit 1
[ "$MAHI_SKILL_COUNT" = 2 ] || exit 2
"""
                self.run_script(language, body, env=env)
                self.assertEqual((home / "skills" / "Same" / "SKILL.md").read_text(), "primary")
                self.assertEqual((home / "backup" / "skills" / "user" / "SKILL.md").read_text(), "original")


if __name__ == "__main__":
    unittest.main()
