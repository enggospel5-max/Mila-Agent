#!/usr/bin/env python3
"""Evidence-based, read-only audit of a user-supplied AutoClicker+ .cmmbk archive.

This tool reports what is actually present in the backup and extracted Flutter AOT
strings. It never executes actions, decrypts opaque metadata, or infers missing schemas.
"""
from __future__ import annotations
import argparse
import collections
import hashlib
import json
from pathlib import Path
import re
import zipfile

MAX_ARCHIVE = 32 * 1024 * 1024
MAX_ENTRY = 12 * 1024 * 1024


def safe_name(name: str) -> str:
    name = name.replace("\\", "/")
    if name.startswith("/") or re.match(r"^[A-Za-z]:", name):
        raise ValueError(f"absolute path rejected: {name}")
    parts = [p for p in name.split("/") if p not in ("", ".")]
    if any(p == ".." for p in parts):
        raise ValueError(f"path traversal rejected: {name}")
    return "/".join(parts)


def bundle_id(path: str) -> str:
    if path.startswith("image_file/"):
        return "root"
    return path.split("/", 1)[0] if "/" in path else "root"


def checked_followups(actions: list[dict]) -> tuple[int, list[str]]:
    known = {a.get("key") for a in actions if a.get("key")}
    checked = 0
    missing: list[str] = []
    fields = ("clickResult", "folderResult", "jumpResult")
    for action in actions:
        rec = action.get("recognizeInfo") or {}
        for outcome in ("successResult", "retryResult", "failResult"):
            result = rec.get(outcome) or {}
            for field in fields:
                ref = result.get(field)
                if not isinstance(ref, dict) or not ref.get("isChecked"):
                    continue
                checked += 1
                key = ref.get("actionKey", "")
                if not key or key not in known:
                    missing.append(str(key))
    return checked, missing


def audit(archive: Path, aot_strings: Path | None) -> dict:
    raw = archive.read_bytes()
    if len(raw) > MAX_ARCHIVE:
        raise ValueError(f"archive exceeds {MAX_ARCHIVE} byte audit limit")
    records: dict[str, dict[str, bytes]] = collections.defaultdict(dict)
    entries = []
    expanded_total = 0
    with zipfile.ZipFile(archive) as zf:
        for item in zf.infolist():
            if item.is_dir():
                continue
            name = safe_name(item.filename)
            if item.file_size > MAX_ENTRY:
                raise ValueError(f"entry exceeds per-file limit: {name}")
            data = zf.read(item)
            expanded_total += len(data)
            if expanded_total > MAX_ARCHIVE:
                raise ValueError("expanded archive exceeds size limit")
            entries.append({"path": name, "size": len(data), "sha256": hashlib.sha256(data).hexdigest(), "bundle": bundle_id(name)})
            leaf = name.rsplit("/", 1)[-1]
            if leaf in {"task_info.json", "action_info.json", "folder_task_info.json", "variable_info.json", "base_info.json"}:
                records[bundle_id(name)][leaf] = data
    bundles = []
    global_action_types = collections.Counter()
    all_config_field_counts = collections.Counter()
    unresolved = []
    total_tasks = total_actions = total_folders = total_variables = 0
    for bid, files in records.items():
        if "task_info.json" not in files or "action_info.json" not in files:
            continue
        tasks = json.loads(files["task_info.json"])
        actions = json.loads(files["action_info.json"])
        folders = json.loads(files.get("folder_task_info.json", b"[]"))
        variables = json.loads(files.get("variable_info.json", b"[]"))
        type_counts = collections.Counter(a.get("type", "unknown") for a in actions)
        global_action_types.update(type_counts)
        total_tasks += len(tasks); total_actions += len(actions)
        total_folders += len(folders); total_variables += len(variables)
        keys = {a.get("key") for a in actions if a.get("key")}
        folder_markers = [a for a in actions if a.get("type") == "folder"]
        folder_child_counts = {}
        for marker in folder_markers:
            info = marker.get("folderInfo") or {}
            fkey = info.get("key", "")
            folder_child_counts[fkey] = sum(1 for a in actions if a.get("folderKey") == fkey)
        checked, missing = checked_followups(actions)
        unresolved.extend({"bundle": bid, "action_key": key} for key in missing)
        for action in actions:
            for field in ("areaClickInfo", "miniProgramInfo", "setVariableBatchInfo", "setVariableInfoChoiceDialogInfo",
                          "intentUri", "gesturePoint", "gestureLineList", "variableKeyInfo", "checkVariableInfo",
                          "operateVariableInfo", "operateVariablesInfo", "subTaskInfo", "netRequestInfo", "alertInfo"):
                if action.get(field) is not None:
                    all_config_field_counts[field] += 1
        task_summaries = []
        for task in tasks:
            task_summaries.append({
                "name": task.get("name"), "key": task.get("key"), "type": task.get("type"),
                "task_action_records": sum(1 for a in actions if a.get("taskInfoKey") == task.get("key")),
                "stop_info": task.get("stopInfo"), "schedule": {
                    "alarmMode": task.get("alarmMode"), "interval": task.get("interval"),
                    "startGap": task.get("startGap"), "isFixedIntervalTaskEnable": task.get("isFixedIntervalTaskEnable")
                },
                "display": {"displayDialogType": task.get("displayDialogType"), "isShowStatus": task.get("isShowStatus")},
                "icon_info": task.get("iconInfo")
            })
        button_details = []
        for action in actions:
            if action.get("type") != "buttonRecognize":
                continue
            info = action.get("recognizeInfo") or {}
            for button in info.get("orButtonInfoList") or []:
                button_details.append({
                    "text_present": bool(button.get("text")), "id_present": bool(button.get("id")),
                    "description_present": bool(button.get("desc")), "package_name": button.get("packageName"),
                    "class_name": button.get("className"), "rect_flatten": button.get("rectFlatten"),
                    "recognition_rect": button.get("recognizeRectFlatten"), "full_match": button.get("isFullMatch"),
                    "full_recognition": button.get("isFullRecognize"), "click_index": button.get("clickIndex"),
                    "search_type": button.get("searchType")
                })
        bundles.append({
            "bundle_id": bid, "tasks": task_summaries, "task_count": len(tasks), "action_count": len(actions),
            "action_type_counts": dict(type_counts), "shared_other_records": sum(1 for a in actions if a.get("taskInfoKey") == "other"),
            "checked_followup_references": checked, "unresolved_checked_followups": missing,
            "folder_child_counts": folder_child_counts, "folder_record_count": len(folders),
            "variable_record_count": len(variables), "base_info_present_opaque": "base_info.json" in files,
            "button_recognition_details": button_details,
            "non_null_config_fields": {k: v for k, v in all_config_field_counts.items()}
        })
    aot_features = []
    if aot_strings and aot_strings.exists():
        text = aot_strings.read_text(encoding="utf-8", errors="replace")
        for feature in [
            "AreaClickInfo", "SetVariableBatchDialog", "SetVariableInfoChoiceDialogInfo", "MiniProgramInfo",
            "PanelTileService", "ImageWidgetProvider", "ImageWidgetConfigActivity", "HandleCmmbkActivity",
            "HandleCmmUriActivity", "ActionHistory", "TaskHistory", "TaskStopCountDown", "dupClick",
            "isEnableFailScreenshot", "isEnableBatchEditDurationTime", "recognizeRectFlatten",
            "showButtonInfoBatchEditDialog", "showImageInfoBatchEditDialog", "isShowDuration", "TaskCountDownStopDurationTime"
        ]:
            aot_features.append({"symbol": feature, "found": feature in text})
    return {
        "archive": {"filename": archive.name, "compressed_size": len(raw), "sha256": hashlib.sha256(raw).hexdigest(),
                    "expanded_entry_bytes": expanded_total, "entries": entries},
        "summary": {"bundle_count": len(bundles), "task_count": total_tasks, "action_count": total_actions,
                    "folder_record_count": total_folders, "variable_record_count": total_variables,
                    "action_type_counts": dict(global_action_types), "checked_followup_reference_count": sum(b["checked_followup_references"] for b in bundles),
                    "unresolved_checked_followup_references": unresolved,
                    "non_null_config_field_counts": dict(all_config_field_counts)},
        "bundles": bundles,
        "aot_feature_symbols": aot_features,
        "interpretation": {
            "confirmed": "Fields with non-null values in this backup; action refs and folder relations validated within the bundle.",
            "aot_only": "Flutter AOT string/symbol found, but this backup does not provide a populated data example for its schema.",
            "not_recoverable": "Original Dart source and proprietary model internals are not reconstructed by this audit."
        }
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("archive", type=Path)
    parser.add_argument("--aot-strings", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    result = audit(args.archive, args.aot_strings)
    serialized = json.dumps(result, ensure_ascii=False, indent=2)
    if args.output:
        args.output.write_text(serialized + "\n", encoding="utf-8")
    print(json.dumps(result["summary"], ensure_ascii=False, indent=2))
    print(f"Audit written: {args.output}" if args.output else "")

if __name__ == "__main__":
    main()
