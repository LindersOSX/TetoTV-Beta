package dev.animetv.anime_tv.aniyomi

import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class AniyomiWorkerLifecycleTest {
    @Test fun cancellationBeforeSubmissionDoesNotHandOffRequestResources() {
        val lifecycle = AniyomiWorkerLifecycle()
        lifecycle.beginTermination()
        assertFalse(lifecycle.submitRequest(Executor { error("must not enqueue") }) {})
    }

    @Test fun cancellationBetweenCheckAndEnqueueIsNotAnUnhandledRejection() {
        val lifecycle = AniyomiWorkerLifecycle()
        val racingExecutor = Executor {
            lifecycle.beginTermination()
            throw RejectedExecutionException("shutdown")
        }
        assertFalse(lifecycle.submitRequest(racingExecutor) { error("must not run") })
    }

    @Test fun liveWorkerDoesNotHideUnexpectedExecutorFailure() {
        val lifecycle = AniyomiWorkerLifecycle()
        assertThrows(RejectedExecutionException::class.java) {
            lifecycle.submitRequest(Executor { throw RejectedExecutionException() }) {}
        }
        val runs = AtomicInteger()
        assertTrue(lifecycle.submitRequest(Executor { it.run() }) { runs.incrementAndGet() })
        assertEquals(1, runs.get())
    }

    @Test fun fatalFailuresReceiveOnlyTheClosedOperationStage() {
        assertEquals("source_search", AniyomiWorkerFailureAttribution.stage("search"))
        assertEquals("source_videos", AniyomiWorkerFailureAttribution.stage("videos"))
        assertEquals("source_pages", AniyomiWorkerFailureAttribution.stage("pages"))
        assertEquals("source_chapters", AniyomiWorkerFailureAttribution.stage("chapters"))
        assertEquals("source_operation", AniyomiWorkerFailureAttribution.stage("private-url"))
    }

    @Test fun terminationIsIdempotentAndPreventsNewCleanupTasks() {
        val watchdog = Executors.newSingleThreadScheduledExecutor()
        val lifecycle = AniyomiWorkerLifecycle()
        try {
            assertTrue(lifecycle.beginTermination())
            assertFalse(lifecycle.beginTermination())
            assertFalse(lifecycle.scheduleTermination(watchdog, 0) {})
        } finally {
            watchdog.shutdownNow()
        }
    }

    @Test fun aConcurrentWatchdogShutdownIsAnExpectedTeardownOutcome() {
        val watchdog = Executors.newSingleThreadScheduledExecutor()
        val lifecycle = AniyomiWorkerLifecycle()
        watchdog.shutdownNow()

        assertFalse(lifecycle.scheduleTermination(watchdog, 0) {})
    }

    @Test fun anActiveWorkerRunsItsScheduledTerminationOnce() {
        val watchdog = Executors.newSingleThreadScheduledExecutor()
        val lifecycle = AniyomiWorkerLifecycle()
        val calls = AtomicInteger()
        try {
            assertTrue(
                lifecycle.scheduleTermination(watchdog, 0) {
                    if (lifecycle.beginTermination()) calls.incrementAndGet()
                },
            )
            watchdog.shutdown()
            assertTrue(watchdog.awaitTermination(2, TimeUnit.SECONDS))
            assertEquals(1, calls.get())
            assertTrue(lifecycle.isTerminating)
        } finally {
            watchdog.shutdownNow()
        }
    }
}
