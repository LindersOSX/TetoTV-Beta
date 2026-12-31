package dev.animetv.anime_tv

import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DiscordSdkVersionCacheTest {
    @Test fun `reads never invoke SDK and repeated attachment schedules only once`() {
        val tasks = mutableListOf<Runnable>()
        var calls = 0
        val cache = DiscordSdkVersionCache(Executor { tasks.add(it) }) {
            calls++
            "1.2.3"
        }
        repeat(100) {
            cache.loadOnce()
            assertEquals("unavailable", cache.version)
        }
        assertEquals(0, calls)
        assertEquals(1, tasks.size)
        tasks.single().run()
        repeat(100) { assertEquals("1.2.3", cache.version) }
        cache.loadOnce()
        assertEquals(1, calls)
        assertEquals(1, tasks.size)
    }

    @Test fun `blocked SDK does not block readers or enqueue more work`() {
        val started = CountDownLatch(1)
        val release = CountDownLatch(1)
        val completed = CountDownLatch(1)
        val worker = Executors.newSingleThreadExecutor()
        val reader = Executors.newSingleThreadExecutor()
        try {
            val caller = Thread.currentThread().id
            val cache = DiscordSdkVersionCache(worker) {
                assertNotEquals(caller, Thread.currentThread().id)
                started.countDown()
                try {
                    assertTrue(release.await(5, TimeUnit.SECONDS))
                    "1.2.3"
                } finally {
                    completed.countDown()
                }
            }
            cache.loadOnce()
            assertTrue(started.await(2, TimeUnit.SECONDS))
            val read = reader.submit<String> {
                repeat(1000) { cache.loadOnce() }
                cache.version
            }
            assertEquals("unavailable", read.get(2, TimeUnit.SECONDS))
            release.countDown()
            assertTrue(completed.await(2, TimeUnit.SECONDS))
            // The next executor task runs after the cache assignment.
            assertEquals("1.2.3", worker.submit<String> { cache.version }.get(2, TimeUnit.SECONDS))
        } finally {
            release.countDown()
            worker.shutdownNow()
            reader.shutdownNow()
        }
    }

    @Test fun `optional metadata failures keep safe value without retry loops`() {
        for (failure in listOf(IllegalStateException("unavailable"), UnsatisfiedLinkError("missing"))) {
            val tasks = mutableListOf<Runnable>()
            val cache = DiscordSdkVersionCache(Executor { tasks.add(it) }) { throw failure }
            cache.loadOnce()
            tasks.single().run()
            cache.loadOnce()
            assertEquals("unavailable", cache.version)
            assertEquals(1, tasks.size)
        }
    }

    @Test fun `blank SDK metadata and rejected executor remain nonfatal`() {
        val tasks = mutableListOf<Runnable>()
        val blank = DiscordSdkVersionCache(Executor { tasks.add(it) }) { " " }
        blank.loadOnce()
        tasks.single().run()
        assertEquals("unavailable", blank.version)
        val rejected = DiscordSdkVersionCache(Executor { throw RejectedExecutionException() }) {
            error("must not run")
        }
        rejected.loadOnce()
        assertEquals("unavailable", rejected.version)
    }
}
