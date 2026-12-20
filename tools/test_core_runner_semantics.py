#!/usr/bin/env python3
"""Host-side regression checks for Mila's temporary action-sequence invariants.

The sequence tests are an executable model of the runner's marker algorithm; they
are not a substitute for instrumentation tests on Android AccessibilityService.
"""
from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SERVICE_PATH = ROOT / "app/src/main/java/com/mila/agent/AutomationAccessibilityService.java"


class SegmentRunnerModel:
    """Small mirror of insertTemporarySegment/removeInjectedRange index rules."""

    def __init__(self, steps):
        self.steps = [dict(step) for step in steps]
        self.index = 0

    @staticmethod
    def is_marker(step):
        return step.get("type") in ("__mila_cleanup_injected", "__mila_failure_resume")

    def _adjust_for_insert(self, insertion, amount):
        for marker in self.steps:
            if not self.is_marker(marker):
                continue
            start = marker.get("remove_start", -1)
            count = marker.get("remove_count", 0)
            if start < 0 or count <= 0:
                continue
            end = start + count
            if insertion <= start:
                marker["remove_start"] = start + amount
            elif insertion < end:
                marker["remove_count"] = count + amount

    def insert(self, insertion, additions, source="test"):
        amount = len(additions) + 1
        self._adjust_for_insert(insertion, amount)
        marker = {
            "type": "__mila_cleanup_injected",
            "remove_start": insertion,
            "remove_count": amount,
            "injection_source": source,
        }
        self.steps[insertion:insertion] = [dict(row) for row in additions] + [marker]
        self.index = insertion

    def remove(self, start, count):
        if start < 0 or count <= 0 or start >= len(self.steps):
            return
        amount = min(count, len(self.steps) - start)
        end = start + amount
        del self.steps[start:end]
        for marker in self.steps:
            if not self.is_marker(marker):
                continue
            marker_start = marker.get("remove_start", -1)
            marker_count = marker.get("remove_count", 0)
            if marker_start < 0 or marker_count <= 0:
                continue
            marker_end = marker_start + marker_count
            if end <= marker_start:
                marker["remove_start"] = max(0, marker_start - amount)
            elif start >= marker_start and end <= marker_end:
                marker["remove_count"] = max(1, marker_count - amount)
        if self.index >= end:
            self.index -= amount
        elif self.index > start:
            self.index = start
        self.index = max(0, min(self.index, len(self.steps)))

    def cleanup_marker(self, marker):
        self.remove(marker.get("remove_start", -1), marker.get("remove_count", 0))

    def cleanup_skipped(self, destination):
        safe_destination = max(0, min(destination, len(self.steps)))
        for _ in range(100):
            removed = False
            for index in range(min(safe_destination, len(self.steps))):
                marker = self.steps[index]
                if not self.is_marker(marker):
                    continue
                start = marker.get("remove_start", -1)
                count = marker.get("remove_count", 0)
                if start >= 0 and count > 0 and start + count - 1 == index:
                    self.remove(start, count)
                    safe_destination = max(0, safe_destination - count)
                    removed = True
                    break
            if not removed:
                break
        self.index = max(0, min(safe_destination, len(self.steps)))


class RunnerDispatchModel:
    """Model of the single-advance/in-flight/pause continuation contract."""

    def __init__(self):
        self.pending = None
        self.async_pending = False
        self.paused = False
        self.continuation = None
        self.advances = 0
        self.trace = []

    def schedule(self, kind, callback):
        # The Java runner owns at most one future transition.
        self.pending = (kind, callback)

    def timed(self, callback):
        self.async_pending = True
        def finish():
            self.async_pending = False
            if self.paused:
                self.continuation = callback
            else:
                callback()
        self.schedule("timed", finish)

    def poll(self, callback):
        self.async_pending = True
        def finish():
            self.async_pending = False
            callback()
        self.schedule("poll", finish)

    def fire(self):
        if self.pending is None:
            return
        _, callback = self.pending
        self.pending = None
        callback()

    def resume(self):
        if not self.paused or self.async_pending:
            return False
        self.paused = False
        if self.continuation is not None:
            callback = self.continuation
            self.continuation = None
            callback()
        else:
            self.schedule("advance", self.advance)
        return True

    def advance(self):
        if not self.paused:
            self.advances += 1
            self.trace.append("advance")




class CoreRunnerRegressionTests(unittest.TestCase):
    def test_success_followups_do_not_accumulate_across_loop_iterations(self):
        runner = SegmentRunnerModel([{"type": "source"}, {"type": "tail"}])
        trace = []
        for _ in range(2):
            trace.append("source")
            runner.index = 1
            runner.insert(1, [{"type": "success_followup"}], "action_success")
            trace.append(runner.steps[runner.index]["type"])
            runner.index += 1
            marker = runner.steps[runner.index]
            runner.index += 1
            runner.cleanup_marker(marker)
        self.assertEqual(trace, ["source", "success_followup", "source", "success_followup"])
        self.assertEqual([s["type"] for s in runner.steps], ["source", "tail"])

    def test_nested_microtask_cleanup_preserves_parent_segment(self):
        runner = SegmentRunnerModel([{"type": "tail"}])
        runner.insert(0, [{"type": "outer_a"}, {"type": "outer_b"}], "outer")
        self.assertEqual([s["type"] for s in runner.steps], [
            "outer_a", "outer_b", "__mila_cleanup_injected", "tail"
        ])
        runner.index = 1  # outer_a completed; nested sequence is inserted here
        runner.insert(1, [{"type": "inner"}], "microtask")
        self.assertEqual([s["type"] for s in runner.steps], [
            "outer_a", "inner", "__mila_cleanup_injected", "outer_b",
            "__mila_cleanup_injected", "tail"
        ])
        runner.index = 2  # inner cleanup marker is now current
        inner_marker = runner.steps[runner.index]
        runner.index += 1
        runner.cleanup_marker(inner_marker)
        self.assertEqual([s["type"] for s in runner.steps], [
            "outer_a", "outer_b", "__mila_cleanup_injected", "tail"
        ])
        runner.index = 2
        outer_marker = runner.steps[runner.index]
        runner.index += 1
        runner.cleanup_marker(outer_marker)
        self.assertEqual([s["type"] for s in runner.steps], ["tail"])

    def test_jump_over_injected_range_removes_temporary_actions(self):
        runner = SegmentRunnerModel([
            {"type": "prefix"}, {"type": "destination"}, {"type": "tail"}
        ])
        runner.insert(1, [{"type": "temporary_a"}, {"type": "temporary_b"}], "retry_actions")
        # Jump destination is after the temporary segment in the expanded sequence.
        expanded_destination = 4
        runner.cleanup_skipped(expanded_destination)
        self.assertEqual([s["type"] for s in runner.steps], [
            "prefix", "destination", "tail"
        ])
        self.assertEqual(runner.index, 1)

    def test_resume_cannot_race_an_in_flight_gesture_or_worker(self):
        runner = RunnerDispatchModel()
        runner.paused = True
        runner.async_pending = True
        self.assertFalse(runner.resume())
        self.assertEqual(runner.advances, 0)
        runner.async_pending = False
        self.assertTrue(runner.resume())
        runner.fire()
        self.assertEqual(runner.advances, 1)

    def test_timed_action_paused_mid_wait_resumes_from_its_continuation(self):
        runner = RunnerDispatchModel()
        runner.paused = True
        runner.timed(lambda: runner.trace.append("continue-current-action"))
        self.assertFalse(runner.resume())
        runner.fire()
        self.assertEqual(runner.trace, [])
        self.assertTrue(runner.resume())
        self.assertEqual(runner.trace, ["continue-current-action"])
        self.assertEqual(runner.advances, 0)

    def test_duplicate_runner_schedules_are_coalesced(self):
        runner = RunnerDispatchModel()
        runner.schedule("advance", runner.advance)
        runner.schedule("advance", runner.advance)
        runner.fire()
        runner.fire()
        self.assertEqual(runner.advances, 1)

    def test_pause_during_repeat_tap_interval_holds_the_next_tap(self):
        runner = RunnerDispatchModel()
        runner.paused = True
        runner.timed(lambda: runner.trace.append("next-tap"))
        runner.fire()
        self.assertEqual(runner.trace, [])
        runner.resume()
        self.assertEqual(runner.trace, ["next-tap"])

    def test_task_runtime_and_action_attempt_limits_are_enforced_and_cancelled(self):
        source = SERVICE_PATH.read_text(encoding="utf-8")
        start = source[source.index("private void startTask("):source.index("private void captureButtonText(")]
        runner = source
        stop = source[source.index("private void stopTask("):source.index("private void showGestureTrail(")]
        self.assertIn('task.optInt("max_runtime_seconds", 0)', start)
        self.assertIn('task.optInt("max_action_executions", 0)', start)
        self.assertIn('handler.postDelayed(maxRuntimeStopRunnable, maxRuntimeMs)', start)
        self.assertIn('SystemClock.elapsedRealtime() - taskStartedElapsedAtMs >= maxRuntimeMs', runner)
        self.assertIn('actionExecutions >= maxActionExecutions', runner)
        self.assertIn('maxRuntimeStopRunnable = null;', stop)
        self.assertIn('handler.removeCallbacks(maxRuntimeStopRunnable)', stop)

    def test_selected_recognition_region_scales_and_applies_to_ocr(self):
        source = SERVICE_PATH.read_text(encoding="utf-8")
        region = source[source.index("private int[] recognitionRegion("):source.index("private void recognizeStep(")]
        self.assertIn('getRealMetrics(metrics)', region)
        self.assertIn('frame.getWidth() / (double)', region)
        self.assertIn('frame.getHeight() / (double)', region)
        self.assertIn('ScreenRecognition.containsText(frame', source)
        self.assertIn('ocrRegion[0], ocrRegion[1], ocrRegion[2], ocrRegion[3]', source)

    def test_app_wide_delay_batch_duration_and_wait_range_settings_are_connected(self):
        store = (ROOT / "app/src/main/java/com/mila/agent/TaskStore.java").read_text(encoding="utf-8")
        main = (ROOT / "app/src/main/java/com/mila/agent/MainActivity.java").read_text(encoding="utf-8")
        service = SERVICE_PATH.read_text(encoding="utf-8")
        for token in ("CONFIG_ACTION_DELAY_ENABLED", "CONFIG_BATCH_DURATION_EDIT_ENABLED", "CONFIG_RANDOM_WAIT_MIN_MS", "CONFIG_RANDOM_WAIT_MAX_MS"):
            self.assertIn(token, store)
        self.assertIn('TaskStore.actionDelayEnabled(this) ? clamp(step.optInt("delay_ms"', service)
        self.assertIn('Enable batch duration editing for selected actions', main)
        self.assertIn('Default random-wait minimum', main)
        self.assertIn('Default random-wait maximum', main)
        self.assertIn('"application_settings"', store)
        self.assertIn('"action_delay_enabled"', store)
        self.assertIn('"batch_duration_edit_enabled"', store)

    def test_action_history_records_outcomes_durations_and_stop_state(self):
        service = SERVICE_PATH.read_text(encoding="utf-8")
        main = (ROOT / "app/src/main/java/com/mila/agent/MainActivity.java").read_text(encoding="utf-8")
        self.assertIn("private void startActionTrace(JSONObject step, int stepIndex, String type)", service)
        self.assertIn("private void finishActionTrace(JSONObject step, String result, String message)", service)
        self.assertIn('finishActionTrace(step, "success", "")', service)
        self.assertIn('finishActionTrace(step, success ? "success" : "failed"', service)
        self.assertIn('activeActionTraceStep != null', service)
        self.assertIn('historyMatches(item, q, selectedOutcome)', main)
        self.assertIn('detail.optString("result", "recorded")', main)

    def test_deferred_action_traces_close_for_compound_runner_lifecycles(self):
        source = SERVICE_PATH.read_text(encoding="utf-8")
        search_case = source[source.index('case "search_web":'):source.index('case "read_page_text":')]
        self.assertIn('postTimedCompletion(Math.max(350L, delay), () -> completeStep(step, 0))', search_case)
        microtask_case = source[source.index('case "microtask":'):source.index('case "wake_screen":')]
        conditional_method = source[source.index('private void executeConditionalBranchGroup('):source.index('private boolean evaluateConditionalBranch(')]
        self.assertIn('attachDeferredParentTraceToInsertedSegment(inline.length(), step)', microtask_case)
        self.assertIn('attachDeferredParentTraceToInsertedSegment(selectedActions.length(), step)', conditional_method)
        self.assertIn('private void attachDeferredParentTraceToInsertedSegment(', source)
        cleanup_case = source[source.index('case "__mila_cleanup_injected":'):source.index('case "__mila_failure_resume":')]
        self.assertIn('finishDeferredParentTrace(step, "success", "Nested action group completed")', cleanup_case)
        subtask_case = source[source.index('case "run_subtask":'):source.index('case "subtask_start":')]
        self.assertIn('attachSubtaskSuccessActions(step)', subtask_case)
        end_case = source[source.index('case "subtask_end":'):source.index('case "stop_subtask":')]
        self.assertIn('finishDeferredParentTrace(step, "success", "Subtask completed")', end_case)
        attach = source[source.index('private void attachSubtaskSuccessActions('):source.index('private boolean insertSubtask(')]
        self.assertIn('__mila_parent_trace_id', attach)
        self.assertIn('private void finishDeferredParentTrace(', source)
        stop = source[source.index('private void stopTask('):source.index('private void showGestureTrail(')]
        self.assertIn('finishDeferredParentTrace(marker, traceStopResult', stop)
        trace_finish = source[source.index('private void finishActionTraceById('):source.index('private void finishDeferredParentTrace(')]
        self.assertIn('"running".equals(detail.optString("result", "running"))', trace_finish)

    def test_imported_copy_text_targets_the_reference_editable_field_index(self):
        importer = (ROOT / "app/src/main/java/com/mila/agent/CmmbkImporter.java").read_text(encoding="utf-8")
        service = SERVICE_PATH.read_text(encoding="utf-8")
        copy_case = importer[importer.index('case "copyText":'):importer.index('case "stopTask":')]
        paste_case = service[service.index('case "paste_text_group"'):service.index('case "random_number"')]
        helper = service[service.index("private boolean pasteTextAtEditableIndex("):service.index("private void attachSubtaskSuccessActions(")]
        self.assertIn('groupInfo.optInt("inputViewIndex", -1)', copy_case)
        self.assertIn('step.put("input_view_index", inputViewIndex)', copy_case)
        self.assertIn('step.optInt("input_view_index", -1)', paste_case)
        self.assertIn("pasteTextAtEditableIndex(expandedValue, inputViewIndex)", paste_case)
        self.assertIn("findEditableNode(clamp(wantedIndex, 0, 500))", helper)
        self.assertIn("ACTION_FOCUS", helper)
        self.assertIn("ACTION_PASTE", helper)

    def test_runtime_source_contains_the_core_execution_guards(self):
        source = SERVICE_PATH.read_text(encoding="utf-8")
        self.assertIn("private final Handler executionHandler", source)
        self.assertIn("private Runnable scheduledRunnerAdvance", source)
        self.assertIn("private boolean asyncOperationPending", source)
        self.assertIn("private Runnable pausedActionContinuation", source)
        self.assertIn("if (stopped || paused || asyncOperationPending || runningSteps == null) return;", source)
        self.assertIn("if (asyncOperationPending)", source[source.index("private void resumeTask()"):source.index("private void postRunnerAdvance(")])
        self.assertIn("postTimedCompletion(interval, () -> dispatchTapAt", source)
        self.assertIn("if (paused) {\n                pausedActionContinuation = completion;", source)
        self.assertIn("executionHandler.removeCallbacksAndMessages(null)", source)
        stop = source[source.index("private void stopTask("):source.index("private void showGestureTrail(")]
        self.assertNotIn("handler.removeCallbacksAndMessages(null)", stop)
        self.assertIn("retryAttemptsByStep.getOrDefault(retryKey, 0)", source)
        self.assertIn("private String runtimeStepId(JSONObject step)", source)
        self.assertIn("clearRetryState(step)", source)
        self.assertIn("AccessibilityNodeInfo.obtain(node)", source)
        self.assertIn("for (AccessibilityNodeInfo node : nodes) recycleNode(node)", source)
        self.assertIn("for (AccessibilityNodeInfo node : queue) recycleNode(node)", source)
        for message in (
            "Android cancelled the tap gesture",
            "Android rejected the tap gesture",
            "Android cancelled the multi-touch tap",
            "Android rejected the multi-touch tap",
            "Android cancelled the multi-finger swipe",
            "Android rejected the multi-finger swipe",
            "Android cancelled the touch gesture",
            "Android rejected the touch gesture",
        ):
            self.assertIn(message, source)


if __name__ == "__main__":
    unittest.main(verbosity=2)
