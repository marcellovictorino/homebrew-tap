# updater: marcellovictorino/pill
class Pill < Formula
  include Language::Python::Virtualenv

  desc "Run the Pi coding agent with local models served by llama.cpp"
  homepage "https://github.com/marcellovictorino/pill"
  url "https://github.com/marcellovictorino/pill/archive/refs/tags/v0.6.0.tar.gz"
  sha256 "a5971d9347d65859e5f06cb3a7a0ff6e227032832d074497907e5689bee1a256" # checksum: set by the updater
  license "MIT"
  revision 1
  head "https://github.com/marcellovictorino/pill.git", branch: "main"

  # The tag's commit. A source archive has no Git data, so it is stamped in.
  COMMIT = "d840d8f4682e15badccf368de64759564800307d".freeze # commit: set by the updater

  depends_on "go" => :build
  depends_on "llama.cpp"
  depends_on "numpy"
  depends_on "pi-coding-agent"
  depends_on "python@3.14"

  # gguf-radar scans model files for hidden attacks. It is installed in libexec
  # and not linked. The first pill release that scans models uses this copy
  # first, then one on PATH; this formula still builds 0.6.0, which does not call
  # it. Bump the pin with each pill release.
  resource "gguf-radar" do
    url "https://files.pythonhosted.org/packages/ea/5b/14992f0dc22aa3b4cec380b999de6b8c253d488104fe08377a6e45f00931/gguf_radar-0.1.7.tar.gz"
    sha256 "33d699b5ea59b7f2f697fcbb25dd3bf1e0eac573c71023b4f6e71cfa68592942"
  end

  resource "jinja2" do
    url "https://files.pythonhosted.org/packages/df/bf/f7da0350254c0ed7c72f3e33cef02e048281fec7ecec5f032d4aac52226b/jinja2-3.1.6.tar.gz"
    sha256 "0137fb05990d35f1275a587e9aee6d56da821fc83491a0fb838183be43f66d6d"
  end

  resource "markupsafe" do
    url "https://files.pythonhosted.org/packages/38/9b/e422a865e1d5d57d0e509b4e0bf1c1a70a7f6382c29a5aa428df994c8bc8/markupsafe-3.0.4.tar.gz"
    sha256 "2e9ad7dd851bf45fab9f75cbff4cb493fee9979e8d8c7c9c3ee119022518edd6"
  end

  def install
    ldflags = "-X github.com/marcellovictorino/pill/internal/version.buildCommit=#{COMMIT}"
    system "go", "build", *std_go_args(ldflags:)

    # numpy comes from Homebrew (the helper adds it to the venv's path); the venv
    # holds gguf-radar, jinja2 and markupsafe, which is built from its source archive.
    venv = virtualenv_create(libexec, "python3.14")
    venv.pip_install resources
  end

  test do
    output = shell_output("#{bin}/pill version")
    assert_match "version: #{version}", output
    assert_match "commit: #{COMMIT[0, 7]}", output
    assert_match "gguf-radar", shell_output("#{libexec}/bin/gguf-radar --help")
    system libexec/"bin/python", "-c", "import numpy, jinja2, gguf_radar"
  end
end
