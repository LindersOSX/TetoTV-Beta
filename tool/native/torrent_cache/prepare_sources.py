#!/usr/bin/env python3
"""Apply the narrowly pinned cache extension to a disposable libtorrent4j tree."""
import hashlib
from pathlib import Path
import shutil
import sys
import subprocess


def edit(path, expected, anchor, replacement):
    raw = path.read_bytes().replace(b"\r\n", b"\n")
    if b"TETOTV_BOUNDED_CACHE" in raw:
        # Rebuildable disposable Git checkouts may already carry an older
        # version of this extension. Recover only the pinned upstream file;
        # never apply a new patch blindly to a modified source.
        checkout = Path(subprocess.check_output(
            ["git", "-C", str(path.parent), "rev-parse", "--show-toplevel"], text=True).strip())
        raw = subprocess.check_output(["git", "-C", str(checkout), "show",
            "HEAD:" + path.relative_to(checkout).as_posix()]).replace(b"\r\n", b"\n")
    if hashlib.sha256(raw).hexdigest() != expected:
        raise SystemExit(f"Refusing to patch an unknown native source: {path.name}")
    text = raw.decode("utf-8")
    if text.count(anchor) != 1:
        raise SystemExit(f"Native source anchor is not unique: {path.name}")
    path.write_text(text.replace(anchor, replacement), encoding="utf-8", newline="\n")


def main():
    root = Path(sys.argv[1]).resolve()
    extension = Path(__file__).resolve().parent
    torrent = root / "swig/deps/libtorrent"
    header = torrent / "include/libtorrent/aux_/torrent.hpp"
    edit(header, "8662f3c6adeaab954ba66a7bf9c025af080e3039a88e9053efb862570f610546",
         "\t\tvoid piece_passed(piece_index_t index);",
         "\t\tvoid piece_passed(piece_index_t index);\n"
         "\t\t// TETOTV_BOUNDED_CACHE: network-thread-only, no live writes/hashes.\n"
         "\t\tbool evict_streaming_cache_piece(piece_index_t index);")
    cpp = torrent / "src/torrent.cpp"
    method = r'''
    // TETOTV_BOUNDED_CACHE: this is deliberate eviction, NOT corrupt peer data.
    // Do not call piece_failed(), penalize peers, or disable hash verification.
    bool torrent::evict_streaming_cache_piece(piece_index_t const index)
    {
        TORRENT_ASSERT(is_single_thread());
        if (m_abort || m_have_all || !has_picker() || index < piece_index_t(0)
            || index >= m_torrent_file->end_piece()
            || m_picker->piece_priority(index) != dont_download) return false;
        bool const had_piece = m_picker->have_piece(index);
        if (!had_piece) {
            piece_picker::downloading_piece info;
            m_picker->piece_info(index, info);
            // Completion callbacks must finish before resetting partial state.
            // Live pieces keep their slot until their disk/hash fence drains.
            if (info.writing || info.hashing || info.locked || info.passed_hash_check) return false;
            for (auto* p : m_connections) {
                TORRENT_INCREMENT(m_iterating_connections);
                auto downloads = p->download_queue();
                auto requests = p->request_queue();
                for (auto const& b : downloads)
                    if (b.block.piece_index == index && !b.not_wanted) p->cancel_request(b.block, true);
                for (auto const& b : requests)
                    if (b.block.piece_index == index) p->cancel_request(b.block, true);
            }
        }
        bool const was_finished = is_finished();
        m_picker->we_dont_have(index);
        if (had_piece) {
            m_file_progress.clear();
            m_file_progress.init(*m_picker, m_torrent_file->layout());
        }
        update_gauge();
        // Reject outstanding uploads and notify peers supporting lt_donthave.
        for (auto* p : m_connections) {
            TORRENT_INCREMENT(m_iterating_connections);
            p->reject_piece(index);
            p->write_dont_have(index);
        }
        update_peer_interest(was_finished);
        state_updated();
        return true;
    }

'''
    anchor = "\tvoid torrent::piece_passed(piece_index_t const index)"
    edit(cpp, "ff7265cc423c137c91f360053d649e913c4f7e0af7162f2b30c650523de9ed06",
         anchor, method + anchor)
    jni = root / "swig/libtorrent_jni.cpp"
    edit(jni, "aef959c6d169268bef68b42b0c303f94e3082ce98f1017845790dfa60c996376",
         "#define SWIG_VERSION 0x040301",
         '#include "torrent_cache_jni.cpp" // TETOTV_BOUNDED_CACHE\n#define SWIG_VERSION 0x040301')
    for name in ("bounded_piece_store.hpp", "torrent_cache_jni.cpp"):
        shutil.copyfile(extension / name, root / "swig" / name)


if __name__ == "__main__":
    main()
