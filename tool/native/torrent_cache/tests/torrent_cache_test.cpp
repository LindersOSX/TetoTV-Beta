// SPDX-License-Identifier: MIT
// Entirely synthetic data. No public magnets, trackers, DHT or external peers.
#include "../torrent_cache_jni.cpp"
#include <filesystem>
#include <iostream>
#include <thread>
#include <fstream>
#include "libtorrent/aux_/merkle.hpp"

namespace fs = std::filesystem;
namespace lt = libtorrent;
void check(bool value, char const* message) { if (!value) throw std::runtime_error(message); }
constexpr int piece_size = 1024 * 1024;
std::vector<char> bytes(int piece) {
    std::vector<char> value(piece_size);
    for (int i = 0; i < piece_size; ++i) value[i] = char((piece * 17 + i / 7919 + i) % 251);
    return value;
}
void wait_piece(lt::torrent_handle const& handle, int piece) {
    for (int i = 0; i < 600; ++i) {
        if (handle.have_piece(lt::piece_index_t(piece))) return;
        auto status = handle.status();
        if (status.errc) throw std::runtime_error(status.errc.message());
        std::this_thread::sleep_for(std::chrono::milliseconds(10));
    }
    auto status = handle.status();
    throw std::runtime_error("piece timeout " + std::to_string(piece) + " peers=" + std::to_string(status.num_peers)
        + " state=" + std::to_string(int(status.state)));
}
std::vector<char> read_cache(std::string const& path, int piece, int offset, int length) {
    std::shared_ptr<tetotv::cache_state> state;
    { std::lock_guard<std::mutex> lock(tetotv::registry_lock); state = tetotv::registry.at(path).lock(); }
    auto done = std::make_shared<std::promise<std::vector<char>>>();
    auto future = done->get_future();
    lt::post(state->io, [state, done, piece, offset, length] {
        std::vector<char> out(length);
        auto owner = state->owner.lock();
        if (!owner || !owner->have_piece(lt::piece_index_t(piece)) || !state->read(piece, offset, out.data(), length)) out.clear();
        done->set_value(out);
    });
    check(future.wait_for(std::chrono::seconds(5)) == std::future_status::ready, "read callback timeout");
    return future.get();
}

void store_test(fs::path const& root) {
    tetotv::bounded_piece_store store((root / "slots").string(), 8 * piece_size, 1000, 64LL * piece_size);
    auto data = bytes(1);
    std::vector<int> evicted;
    for (int p = 0; p < 20; ++p) {
        check(store.write(p, 0, data.data(), 16384, [&](int old) { evicted.push_back(old); return true; }), "slot write");
    }
    check(store.resident_pieces() == 8, "slot count exceeded cap");
    check(evicted.size() == 12, "old slots not evicted");
    std::array<char, 16384> output{};
    check(!store.read(0, 0, output.data(), output.size()), "evicted bytes returned");
    check(!store.read(19, 16384, output.data(), output.size()), "unwritten bytes returned");
    check(store.read(19, 0, output.data(), output.size()), "current bytes absent");
    check(!store.write(20, 0, data.data(), 16384, [](int) { return false; }), "unsafe eviction permitted");
    check(!store.write(19, -1, data.data(), 16384, [](int) { return true; }), "invalid offset accepted");
    check(fs::file_size(root / "slots") <= store.maximum_file_bytes(), "slot file exceeded budget");
}

void session_test(fs::path const& root, bool v2, bool peers = false) {
    std::cout << "Fixture v2=" << v2 << " loopback peers=" << peers << std::endl;
    fs::create_directory(root / "cache");
    auto path = (root / "cache").string();
    lt::create_torrent creator({ lt::create_file_entry{"synthetic-video.mkv", 192LL * piece_size} }, piece_size,
        v2 ? lt::create_torrent::v2_only : lt::create_torrent::v1_only);
    for (int i = 0; i < 192; ++i) {
        auto data = bytes(i);
        if (!v2) creator.set_hash(lt::piece_index_t(i), lt::hasher(data).final());
        else {
            std::vector<lt::sha256_hash> leaves;
            for (int offset = 0; offset < piece_size; offset += 16384)
                leaves.push_back(lt::hasher256(lt::span<char const>{data.data() + offset, 16384}).final());
            creator.set_hash2(lt::file_index_t(0), lt::piece_index_t::diff_type(i), lt::merkle_root(leaves));
        }
    }
    auto encoded = creator.generate_buf();
    auto add = lt::load_torrent_buffer(encoded);
    std::unique_ptr<lt::session> seeder;
    if (peers) {
        fs::create_directories(root / "seed");
        std::ofstream payload(root / "seed/synthetic-video.mkv", std::ios::binary);
        for (int i = 0; i < 192; ++i) { auto data = bytes(i); payload.write(data.data(), data.size()); }
        payload.close();
        lt::settings_pack options;
        options.set_bool(lt::settings_pack::enable_dht, false);
        options.set_bool(lt::settings_pack::enable_lsd, false);
        options.set_bool(lt::settings_pack::enable_upnp, false);
        options.set_bool(lt::settings_pack::enable_natpmp, false);
        options.set_bool(lt::settings_pack::enable_outgoing_tcp, false);
        options.set_bool(lt::settings_pack::enable_outgoing_utp, false);
        options.set_str(lt::settings_pack::listen_interfaces, "127.0.0.1:0");
        seeder = std::make_unique<lt::session>(lt::session_params(options));
        auto seed = add;
        seed.save_path = (root / "seed").string();
        seed.flags |= lt::torrent_flags::seed_mode;
        seed.flags &= ~lt::torrent_flags::auto_managed;
        seed.flags &= ~lt::torrent_flags::paused;
        seeder->add_torrent(seed);
    }
    lt::settings_pack settings;
    settings.set_bool(lt::settings_pack::enable_dht, false);
    settings.set_bool(lt::settings_pack::enable_lsd, false);
    settings.set_bool(lt::settings_pack::enable_upnp, false);
    settings.set_bool(lt::settings_pack::enable_natpmp, false);
    settings.set_bool(lt::settings_pack::enable_outgoing_tcp, peers);
    settings.set_bool(lt::settings_pack::enable_outgoing_utp, false);
    settings.set_bool(lt::settings_pack::close_redundant_connections, false);
    settings.set_str(lt::settings_pack::listen_interfaces, "127.0.0.1:0");
    lt::session_params params(settings);
    params.disk_io_constructor = [](lt::io_context& io, lt::settings_interface const&, lt::counters&) {
        return std::make_unique<tetotv::cache_disk>(io);
    };
    { std::lock_guard<std::mutex> lock(tetotv::registry_lock); tetotv::pending[path] = 64LL * piece_size; }
    lt::session session(params);
    add.save_path = path;
    add.flags &= ~lt::torrent_flags::auto_managed;
    add.flags &= ~lt::torrent_flags::paused;
    add.file_priorities = { lt::dont_download };
    auto handle = session.add_torrent(add);
    for (int i = 0; i < 600 && handle.status().state == lt::torrent_status::checking_resume_data; ++i)
        std::this_thread::sleep_for(std::chrono::milliseconds(10));
    if (seeder) {
        for (int i = 0; i < 500 && seeder->listen_port() == 0; ++i) std::this_thread::sleep_for(std::chrono::milliseconds(10));
    }
    // Repeated seeks can abandon partially downloaded pieces. Once pending
    // writes/hashes drain, their unwanted slots must also be reclaimable.
    for (int i = 0; !peers && i < 100; ++i) {
        handle.piece_priority(lt::piece_index_t(i), lt::top_priority);
        std::shared_ptr<tetotv::cache_state> state;
        { std::lock_guard<std::mutex> lock(tetotv::registry_lock); state = tetotv::registry.at(path).lock(); }
        auto done = std::make_shared<std::promise<void>>(); auto future = done->get_future();
        lt::post(state->io, [state, i, done] {
            auto data = bytes(i);
            check(state->store.write(i, 0, data.data(), 16384, [&](int victim) {
                auto owner = state->owner.lock();
                return owner && owner->evict_streaming_cache_piece(lt::piece_index_t(victim));
            }), "abandoned partial cache could not wrap");
            done->set_value();
        });
        check(future.wait_for(std::chrono::seconds(5)) == std::future_status::ready, "partial callback timeout");
        handle.piece_priority(lt::piece_index_t(i), lt::dont_download);
    }
    // Sequentially read 144 MiB through a 64 MiB cache, crossing two wraps.
    for (int i = 0; i < 144; ++i) {
        if (i > 0) handle.piece_priority(lt::piece_index_t(i - 1), lt::dont_download);
        handle.piece_priority(lt::piece_index_t(i), lt::top_priority);
        auto data = bytes(i);
        if (peers && i == 0) handle.connect_peer(lt::tcp::endpoint(lt::make_address("127.0.0.1"), seeder->listen_port()));
        if (!peers) handle.add_piece(lt::piece_index_t(i), data.data());
        wait_piece(handle, i);
        auto read = read_cache(path, i, 127, 65536);
        check(read.size() == 65536 && std::equal(read.begin(), read.end(), data.begin() + 127), "verified read differs");
        check(fs::file_size(root / "cache/pieces.cache") <= 64LL * piece_size, "cache grew with episode");
    }
    check(!handle.have_piece(lt::piece_index_t(0)), "evicted piece still advertised");
    check(read_cache(path, 0, 0, 100).empty(), "old slot leaked video from another piece");
    // Seeking backward deliberately re-downloads and re-verifies the piece.
    handle.piece_priority(lt::piece_index_t(143), lt::dont_download);
    handle.piece_priority(lt::piece_index_t(0), lt::top_priority);
    auto data = bytes(0);
    if (!peers) handle.add_piece(lt::piece_index_t(0), data.data());
    wait_piece(handle, 0);
    std::vector<std::thread> readers;
    std::atomic<int> succeeded{0};
    for (int i = 0; i < 3; ++i) readers.emplace_back([&, i] {
        auto out = read_cache(path, 0, i * 100, 32768);
        if (out.size() == 32768 && std::equal(out.begin(), out.end(), data.begin() + i * 100)) ++succeeded;
    });
    for (auto& reader : readers) reader.join();
    check(succeeded == 3, "simultaneous readers differ");
    // Corruption must fail verification, not be served by a successful disk read.
    handle.piece_priority(lt::piece_index_t(0), lt::dont_download);
    handle.piece_priority(lt::piece_index_t(170), lt::top_priority);
    auto bad = bytes(170); bad[77] ^= 63;
    if (!peers) handle.add_piece(lt::piece_index_t(170), bad.data());
    std::this_thread::sleep_for(std::chrono::milliseconds(300));
    if (!peers) {
        check(!handle.have_piece(lt::piece_index_t(170)), "corrupt piece verified");
        check(read_cache(path, 170, 0, 256).empty(), "corrupt piece served");
    }
    auto good = bytes(170);
    if (!peers) handle.add_piece(lt::piece_index_t(170), good.data());
    wait_piece(handle, 170);
    check(!fs::exists(root / "cache/synthetic-video.mkv"), "full episode written");
    session.remove_torrent(handle, lt::session_handle::delete_files);
    for (int i = 0; i < 500; ++i) {
        { std::lock_guard<std::mutex> lock(tetotv::registry_lock); if (tetotv::registry.empty()) return; }
        std::this_thread::sleep_for(std::chrono::milliseconds(10));
    }
    throw std::runtime_error("cache owner not released");
}
int main() {
    auto root = fs::temp_directory_path() / ("tetotv-cache-test-" + std::to_string(std::chrono::steady_clock::now().time_since_epoch().count()));
    fs::create_directory(root);
    try {
        store_test(root);
        session_test(root, false);
        session_test(root, true);
        session_test(root, false, true);
        fs::remove_all(root); // Only the explicit temporary fixture above.
        std::cout << "Bounded slots, eviction, backward seeks, simultaneous reads, verification and teardown passed.\n";
        return 0;
    } catch (std::exception const& e) {
        std::cerr << e.what() << "\n";
        fs::remove_all(root);
        return 1;
    }
}
