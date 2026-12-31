// SPDX-License-Identifier: BSD-3-Clause
// disk_interface follows libtorrent's BSD-licensed custom_storage example.
// Copyright (c) 2017-2018 Steven Siloti, 2019-2021 Arvid Norberg.
// TetoTV additions: bounded disk slots, verified eviction and bounded JNI reads.
#include "bounded_piece_store.hpp"
#include "libtorrent/libtorrent.hpp"
#include "libtorrent/aux_/torrent.hpp"
#include <jni.h>
#include <array>
#include <chrono>
#include <future>
#include <mutex>
#include <unordered_map>

namespace tetotv {
namespace lt = libtorrent;
struct cache_state {
    cache_state(lt::storage_params const& p, std::shared_ptr<void> const& torrent,
        lt::io_context& ioc, std::int64_t capacity)
        : files(p.files), owner(std::static_pointer_cast<lt::aux::torrent>(torrent)),
          io(ioc), path(p.path), store(p.path + "/pieces.cache", p.files.piece_length(),
              p.files.num_pieces(), capacity) {}
    lt::file_storage files;
    std::weak_ptr<lt::aux::torrent> owner;
    lt::io_context& io;
    std::string path;
    bounded_piece_store store;

    // All access (including JNI reads) runs on libtorrent's network thread.
    bool read(int piece, int offset, char* data, int length) {
        if (piece < 0 || piece >= files.num_pieces() || offset < 0 || length < 1
            || offset > files.piece_size(lt::piece_index_t(piece)) - length) return false;
        // Pad file bytes have no peer blocks. Synthesize only metadata-declared
        // padding, never uninitialized or unverified video bytes.
        auto slices = files.map_block(lt::piece_index_t(piece), offset, length);
        int at = 0;
        for (auto const& s : slices) {
            int const count = int(s.size);
            if (files.pad_file_at(s.file_index)) std::fill_n(data + at, count, char(0));
            else if (!store.read(piece, offset + at, data + at, count)) return false;
            at += count;
        }
        return at == length;
    }
};
std::mutex registry_lock;
std::unordered_map<std::string, std::int64_t> pending;
std::unordered_map<std::string, std::weak_ptr<cache_state>> registry;

static lt::storage_error cache_error() {
    return lt::storage_error(lt::error_code(boost::system::errc::io_error, lt::generic_category()),
        lt::operation_t::file_read);
}

class cache_disk final : public lt::disk_interface, public lt::buffer_allocator_interface {
public:
    explicit cache_disk(lt::io_context& io) : m_io(io) {}
    lt::storage_holder new_torrent(lt::storage_params const& p, std::shared_ptr<void> const& t) override {
        std::int64_t capacity;
        {
            std::lock_guard<std::mutex> lock(registry_lock);
            auto found = pending.find(p.path);
            if (found == pending.end()) throw std::runtime_error("unregistered cache");
            capacity = found->second;
            pending.erase(found);
        }
        auto state = std::make_shared<cache_state>(p, t, m_io, capacity);
        lt::storage_index_t index(static_cast<unsigned int>(m_states.size()));
        m_states.push_back(state);
        { std::lock_guard<std::mutex> lock(registry_lock); registry[p.path] = state; }
        return lt::storage_holder(index, *this);
    }
    void remove_torrent(lt::storage_index_t index) override {
        auto& s = m_states.at(static_cast<unsigned int>(index));
        if (s) { std::lock_guard<std::mutex> lock(registry_lock); registry.erase(s->path); }
        s.reset();
        // There is only one leased torrent. Do not accumulate empty slots over
        // a process lifetime of episode transitions.
        while (!m_states.empty() && !m_states.back()) m_states.pop_back();
    }
    void async_read(lt::storage_index_t index, lt::peer_request const& r,
        std::function<void(lt::disk_buffer_holder, lt::storage_error const&)> done, lt::disk_job_flags_t) override {
        char* data = nullptr;
        lt::storage_error error;
        try {
            if (r.length < 1 || r.length > bounded_piece_store::block_bytes) throw std::runtime_error("read limit");
            data = new char[r.length];
            if (!m_states.at(static_cast<unsigned int>(index))->read(int(r.piece), r.start, data, r.length)) error = cache_error();
        } catch (...) { error = cache_error(); }
        lt::post(m_io, [this, done, data, error, size = r.length] {
            done(lt::disk_buffer_holder(*this, data, data ? size : 0), error);
        });
    }
    bool async_write(lt::storage_index_t index, lt::peer_request const& r, char const* data,
        std::shared_ptr<lt::disk_observer>, std::function<void(lt::storage_error const&)> done,
        lt::disk_job_flags_t) override {
        lt::storage_error error;
        try {
            auto& s = *m_states.at(static_cast<unsigned int>(index));
            if (!s.store.write(int(r.piece), r.start, data, r.length, [&](int victim) {
                auto owner = s.owner.lock();
                return owner && owner->evict_streaming_cache_piece(lt::piece_index_t(victim));
            })) error = cache_error();
        } catch (...) { error = cache_error(); }
        lt::post(m_io, [done, error] { done(error); });
        return false;
    }
    void async_hash(lt::storage_index_t index, lt::piece_index_t piece,
        lt::span<lt::sha256_hash> v2, lt::disk_job_flags_t flags,
        std::function<void(lt::piece_index_t, lt::sha1_hash const&, lt::storage_error const&)> done) override {
        lt::storage_error error;
        lt::sha1_hash hash;
        try {
            auto& s = *m_states.at(static_cast<unsigned int>(index));
            lt::hasher h;
            std::array<char, bounded_piece_store::block_bytes> buffer{};
            int size = s.files.piece_size(piece);
            int const v2size = v2.empty() ? 0 : s.files.piece_size2(piece);
            int block = 0;
            for (int offset = 0; offset < size; offset += int(buffer.size()), ++block) {
                int const count = std::min(int(buffer.size()), size - offset);
                if (!s.read(int(piece), offset, buffer.data(), count)) { error = cache_error(); break; }
                if (flags & lt::disk_interface::v1_hash) h.update({ buffer.data(), count });
                if (offset < v2size) {
                    if (block >= v2.size()) { error = cache_error(); break; }
                    v2[block] = lt::hasher256(lt::span<char const>{ buffer.data(), std::min(count, v2size - offset) }).final();
                }
            }
            if (!error) hash = h.final();
        } catch (...) { error = cache_error(); }
        lt::post(m_io, [done, piece, hash, error] { done(piece, hash, error); });
    }
    void async_hash2(lt::storage_index_t index, lt::piece_index_t piece, int offset,
        lt::disk_job_flags_t, std::function<void(lt::piece_index_t, lt::sha256_hash const&, lt::storage_error const&)> done) override {
        lt::storage_error error;
        lt::sha256_hash hash;
        try {
            auto& s = *m_states.at(static_cast<unsigned int>(index));
            std::array<char, bounded_piece_store::block_bytes> buffer{};
            int count = std::min(int(buffer.size()), s.files.piece_size2(piece) - offset);
            if (count < 1 || !s.read(int(piece), offset, buffer.data(), count)) error = cache_error();
            else hash = lt::hasher256(lt::span<char const>{ buffer.data(), count }).final();
        } catch (...) { error = cache_error(); }
        lt::post(m_io, [done, piece, hash, error] { done(piece, hash, error); });
    }
    void async_clear_piece(lt::storage_index_t index, lt::piece_index_t piece,
        std::function<void(lt::piece_index_t)> done) override {
        m_states.at(static_cast<unsigned int>(index))->store.clear_piece(int(piece));
        lt::post(m_io, [done, piece] { done(piece); });
    }
    void async_check_files(lt::storage_index_t, lt::add_torrent_params const*,
        lt::aux::vector<std::string, lt::file_index_t>,
        std::function<void(lt::status_t, lt::storage_error const&)> done) override {
        // No persisted resume data is accepted for this ephemeral cache.
        lt::post(m_io, [done] { done(lt::status_t{}, lt::storage_error{}); });
    }
    void async_set_file_priority(lt::storage_index_t, lt::aux::vector<lt::download_priority_t, lt::file_index_t> p,
        std::function<void(lt::storage_error const&, lt::aux::vector<lt::download_priority_t, lt::file_index_t>)> done) override {
        lt::post(m_io, [done, p = std::move(p)] { done(lt::storage_error{}, p); });
    }
    void async_release_files(lt::storage_index_t, std::function<void()> done) override {
        if (done) lt::post(m_io, std::move(done));
    }
    void async_stop_torrent(lt::storage_index_t i, std::function<void()> done) override {
        async_release_files(i, std::move(done));
    }
    void async_delete_files(lt::storage_index_t, lt::remove_flags_t,
        std::function<void(lt::storage_error const&)> done) override {
        // Manager removes only its validated private session directory after
        // native removal. Never act on torrent-provided paths here.
        lt::post(m_io, [done] { done(lt::storage_error{}); });
    }
    void async_move_storage(lt::storage_index_t, std::string path, lt::move_flags_t,
        std::function<void(lt::status_t, std::string const&, lt::storage_error const&)> done) override {
        lt::post(m_io, [done, path] { done(lt::disk_status::fatal_disk_error, path, cache_error()); });
    }
    void async_rename_file(lt::storage_index_t, lt::file_index_t i, std::string name,
        std::function<void(std::string const&, lt::file_index_t, lt::storage_error const&)> done) override {
        lt::post(m_io, [done, i, name] { done(name, i, cache_error()); });
    }
    void free_disk_buffer(char* buffer) override { delete[] buffer; }
#if TORRENT_DEBUG_BUFFER_POOL
    void rename_buffer(char*, char const*) override {}
#endif
    void settings_updated() override {}
    void abort(bool) override {}
    void submit_jobs() override {}
    void update_stats_counters(lt::counters&) const override {}
    std::vector<lt::open_file_state> get_status(lt::storage_index_t) const override { return {}; }
private:
    lt::io_context& m_io;
    std::vector<std::shared_ptr<cache_state>> m_states;
};

static std::string text(JNIEnv* env, jstring value) {
    if (!value) return {};
    char const* chars = env->GetStringUTFChars(value, nullptr);
    if (!chars) return {};
    std::string result(chars);
    env->ReleaseStringUTFChars(value, chars);
    return result;
}
}

extern "C" {
JNIEXPORT jint JNICALL Java_dev_animetv_anime_1tv_DirectTorrentCacheNative_version(JNIEnv*, jobject) { return 1; }
JNIEXPORT jboolean JNICALL Java_dev_animetv_anime_1tv_DirectTorrentCacheNative_configure(JNIEnv* env, jobject, jobject params) {
    auto field = env->GetFieldID(env->GetObjectClass(params), "swigCPtr", "J");
    if (!field) return false;
    auto ptr = reinterpret_cast<libtorrent::session_params*>(env->GetLongField(params, field));
    if (!ptr) return false;
    ptr->disk_io_constructor = [](libtorrent::io_context& io, libtorrent::settings_interface const&, libtorrent::counters&) {
        return std::make_unique<tetotv::cache_disk>(io);
    };
    return true;
}
JNIEXPORT jboolean JNICALL Java_dev_animetv_anime_1tv_DirectTorrentCacheNative_prepare(JNIEnv* env, jobject, jstring path, jlong bytes) {
    try {
        auto key = tetotv::text(env, path);
        if (key.empty() || bytes < 64LL * 1024 * 1024 || bytes > 128LL * 1024 * 1024) return false;
        std::lock_guard<std::mutex> lock(tetotv::registry_lock);
        if (!tetotv::pending.empty() || !tetotv::registry.empty()) return false;
        tetotv::pending[key] = bytes;
        return true;
    } catch (...) { return false; }
}
JNIEXPORT void JNICALL Java_dev_animetv_anime_1tv_DirectTorrentCacheNative_forget(JNIEnv* env, jobject, jstring path) {
    auto key = tetotv::text(env, path);
    std::lock_guard<std::mutex> lock(tetotv::registry_lock);
    tetotv::pending.erase(key);
}
JNIEXPORT jint JNICALL Java_dev_animetv_anime_1tv_DirectTorrentCacheNative_read(JNIEnv* env, jobject, jstring path,
    jint piece, jint offset, jbyteArray output, jint length) {
    if (!output || length < 1 || length > 65536 || length > env->GetArrayLength(output)) return -1;
    try {
        std::shared_ptr<tetotv::cache_state> state;
        {
            auto key = tetotv::text(env, path);
            std::lock_guard<std::mutex> lock(tetotv::registry_lock);
            auto found = tetotv::registry.find(key);
            if (found == tetotv::registry.end() || !(state = found->second.lock())) return -1;
        }
        using result = std::shared_ptr<std::vector<char>>;
        auto promise = std::make_shared<std::promise<result>>();
        auto future = promise->get_future();
        libtorrent::post(state->io, [state, promise, piece, offset, length] {
            try {
                auto owner = state->owner.lock();
                result bytes;
                if (owner && piece >= 0 && piece < state->files.num_pieces()
                    && owner->have_piece(libtorrent::piece_index_t(piece))) {
                    bytes = std::make_shared<std::vector<char>>(length);
                    if (!state->read(piece, offset, bytes->data(), length)) bytes.reset();
                }
                promise->set_value(bytes);
            } catch (...) { promise->set_value(nullptr); }
        });
        if (future.wait_for(std::chrono::seconds(3)) != std::future_status::ready) return -1;
        auto bytes = future.get();
        if (!bytes) return 0; // Evicted between wait and read: request it again.
        env->SetByteArrayRegion(output, 0, length, reinterpret_cast<jbyte const*>(bytes->data()));
        return length;
    } catch (...) { return -1; }
}
}
