import { useEffect, useMemo, useState } from "react";
import { ArrowRight, ArrowsClockwise, WarningCircle, Waveform as WaveformIcon } from "@phosphor-icons/react";
import { Link, useSearchParams } from "react-router-dom";
import { api } from "../lib/api";
import { useApi, useDebounced, useRefreshEvent } from "../lib/hooks";
import { useToast } from "../contexts";
import type { RecordingSummary, RecordingsResponse } from "../types";
import { cx, dateKey, formatDayHeading } from "../lib/format";
import {
  EmptyState,
  PageHead,
  SearchField,
  SkeletonRows,
  UploadButton,
} from "../components/ui";
import { RecordingRow } from "../components/RecordingRow";

export function RecordingsPage() {
  const [params, setParams] = useSearchParams();
  const contactId = params.get("contact") || "";
  const contactName = params.get("contactName") || "";
  const quality = params.get("quality") || "";
  const category = params.get("category") || "";
  const toast = useToast();
  const [query, setQuery] = useState("");
  const debouncedQuery = useDebounced(query, 280);
  const [page, setPage] = useState(1);
  const [items, setItems] = useState<RecordingSummary[]>([]);
  const [reprocessingBad, setReprocessingBad] = useState(false);

  const path = useMemo(() => {
    const search = new URLSearchParams();
    search.set("page", String(page));
    search.set("page_size", "20");
    if (category) search.set("category", category);
    if (quality === "bad") search.set("quality", "bad");
    if (contactId) search.set("contact_id", contactId);
    if (debouncedQuery.trim()) search.set("q", debouncedQuery.trim());
    return `/api/recordings?${search.toString()}`;
  }, [page, category, quality, contactId, debouncedQuery]);

  const { data, loading, error, reload } = useApi<RecordingsResponse>(path, {
    pollMs: 12000,
  });
  useRefreshEvent(reload);
  const badCount = useApi<{ count: number }>("/api/recordings/bad/count", { pollMs: 12000 });

  const setCategory = (value: string) => {
    const next = new URLSearchParams(params);
    if (value) next.set("category", value);
    else next.delete("category");
    setParams(next, { replace: true });
    setPage(1);
    setItems([]);
  };

  useEffect(() => {
    document.title = "录音 · 声册";
  }, []);

  useEffect(() => {
    setPage(1);
    setItems([]);
  }, [category, quality, contactId, debouncedQuery]);

  useEffect(() => {
    if (!data) return;
    setItems((current) => {
      if (page === 1) return data.items;
      const seen = new Set(current.map((item) => item.id));
      return [...current, ...data.items.filter((item) => !seen.has(item.id))];
    });
  }, [data, page]);

  const groups = useMemo(() => {
    const map = new Map<string, RecordingSummary[]>();
    for (const item of items) {
      const key = dateKey(item.recorded_at);
      const list = map.get(key) ?? [];
      list.push(item);
      map.set(key, list);
    }
    return Array.from(map.entries());
  }, [items]);

  const handleQueryChange = (value: string) => {
    setQuery(value);
    // Searching is global: don't keep a stale scene filter that
    // hides matching calls (e.g. searching 老妈 while 语音备忘 is selected).
    if (value.trim() && category) {
      setCategory("");
    }
  };

  const toggleBadFilter = () => {
    const next = new URLSearchParams(params);
    if (quality === "bad") {
      next.delete("quality");
    } else {
      next.set("quality", "bad");
      next.delete("category");
    }
    setParams(next, { replace: true });
    setPage(1);
    setItems([]);
  };

  const reprocessBad = async () => {
    setReprocessingBad(true);
    try {
      const result = await api.post<{ queued: number }>("/api/recordings/reprocess-bad");
      if (result.queued > 0) {
        await api.post("/api/system/worker", { paused: false });
      }
      toast.show(`已排队重新整理 ${result.queued} 条异常录音。`, "success");
      await badCount.reload();
      await reload();
      window.dispatchEvent(new Event("shengce:refresh"));
    } catch (err) {
      toast.show(err instanceof Error ? err.message : "重新整理失败。", "error");
    } finally {
      setReprocessingBad(false);
    }
  };

  const clearContact = () => {
    const next = new URLSearchParams(params);
    next.delete("contact");
    next.delete("contactName");
    setParams(next, { replace: true });
    setPage(1);
    setItems([]);
  };

  const categoryChips = data?.categories ?? [];
  const audioTotal = categoryChips.reduce((sum, item) => sum + item.count, 0);

  return (
    <div className="page">
      <PageHead
        title="录音"
        description={
          <span className="page-head__meta">
            <span>
              {contactName
                ? `与 ${contactName} 的通话`
                : "按场景分类整理；点开一段录音，查看转写并记下待办"}
            </span>
            {data ? <span>共 {data.total} 段</span> : null}
          </span>
        }
        actions={<UploadButton label="上传录音" accept="audio/*" />}
      />

      <div className="toolbar">
        <div className="segmented segmented--small segmented--wrap" role="group" aria-label="录音分类">
          {[
            { value: "", label: "全部", count: audioTotal },
            ...categoryChips.map((item) => ({ value: item.name, label: item.name, count: item.count })),
          ].map((chip) => (
            <button
              key={chip.value || "all"}
              type="button"
              className={cx("segmented__item", category === chip.value && "is-active")}
              onClick={() => setCategory(chip.value)}
              aria-pressed={category === chip.value}
            >
              {chip.label}
              {chip.count > 0 ? <span className="segmented__count mono">{chip.count}</span> : null}
            </button>
          ))}
        </div>
        <SearchField
          value={query}
          onChange={handleQueryChange}
          placeholder="搜标题、联系人或对话"
          label="搜索录音"
          className="toolbar__search"
        />
        {contactId ? (
          <button type="button" className="filter-chip" onClick={clearContact}>
            只看 {contactName || "这个联系人"}
            <span aria-hidden="true">×</span>
          </button>
        ) : null}
      </div>

      {quality === "bad" || (badCount.data?.count ?? 0) > 0 ? (
        <div className="notice notice--warning recordings-bad">
          <WarningCircle size={20} aria-hidden="true" />
          <div className="recordings-bad__body">
            <strong>
              {(badCount.data?.count ?? 0) > 0
                ? `发现 ${badCount.data?.count} 条转写异常`
                : "没有等待重新整理的异常录音"}
            </strong>
            <p>包括“请用简体中文转写”复读、空转写或提示词残留。可换好模型后一键重新整理。</p>
          </div>
          <div className="recordings-bad__actions">
            <button type="button" className="btn btn--ghost btn--small" onClick={toggleBadFilter}>
              {quality === "bad" ? "查看全部" : "只看异常"}
            </button>
            <button
              type="button"
              className="btn btn--primary btn--small"
              onClick={() => void reprocessBad()}
              disabled={reprocessingBad || (badCount.data?.count ?? 0) === 0}
            >
              <ArrowsClockwise size={14} aria-hidden="true" />
              {reprocessingBad ? "排队中" : "一键重新整理"}
            </button>
          </div>
        </div>
      ) : null}

      {error ? (
        <EmptyState
          title="录音列表没有加载出来"
          action={<button type="button" className="btn btn--primary" onClick={reload}>再试一次</button>}
        >
          <p>{error}</p>
        </EmptyState>
      ) : null}

      {!error && loading && items.length === 0 ? <SkeletonRows count={6} tall /> : null}

      {!error && !loading && items.length === 0 ? (
        <EmptyState
          icon={<WaveformIcon size={26} />}
          title={query ? "没有找到匹配的录音" : "还没有录音"}
          action={
            query ? (
              <button type="button" className="btn btn--secondary" onClick={() => setQuery("")}>
                清空搜索
              </button>
            ) : undefined
          }
        >
          <p>
            {query
              ? "试试更短的关键词，或按联系人和类型筛选。"
              : "手机上传或手动上传的音频会出现在这里，处理完成后可以看对话和摘要。"}
          </p>
        </EmptyState>
      ) : null}

      <div className="rec-groups">
        {groups.map(([key, rows]) => (
          <section className="rec-group" key={key}>
            <h2 className="rec-group__heading">{formatDayHeading(rows[0].recorded_at)}</h2>
            <div className="rec-list">
              {rows.map((recording) => (
                <RecordingRow key={recording.id} recording={recording} />
              ))}
            </div>
          </section>
        ))}
      </div>

      {data && page < data.pages ? (
        <div className="load-more">
          <button
            type="button"
            className="btn btn--secondary"
            onClick={() => setPage((value) => value + 1)}
            disabled={loading}
          >
            {loading ? "正在加载" : "加载更多"}
            <ArrowRight size={15} aria-hidden="true" />
          </button>
          <span className="muted">已显示 {items.length} / {data.total}</span>
        </div>
      ) : null}

      {!loading && items.length > 0 ? (
        <p className="page-footnote">
          自动转写与说话人分段可能有误。重要内容请以原话为准。
          <Link to="/setup" className="inline-link">查看整理说明</Link>
        </p>
      ) : null}
    </div>
  );
}
