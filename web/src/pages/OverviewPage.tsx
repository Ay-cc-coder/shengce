import { useEffect, useState } from "react";
import {
  ArrowRight,
  CheckSquare,
  Clock,
  FileAudio,
  Waveform as WaveformIcon,
} from "@phosphor-icons/react";
import { Link } from "react-router-dom";
import { usePlayer } from "../contexts";
import { useApi, useRefreshEvent } from "../lib/hooks";
import type { ActionItem, Overview } from "../types";
import {
  cx,
  formatDateTime,
  formatDuration,
  formatMonthDay,
  progressFor,
  weekdayName,
} from "../lib/format";
import {
  Avatar,
  EmptyState,
  PageHead,
  PlayButton,
  SkeletonRows,
  StatusPill,
  Tag,
} from "../components/ui";
import { ActionRow } from "../components/ActionRow";
import { Waveform } from "../components/Waveform";

const CATEGORY_TONES = ["amber", "moss", "slate", "clay", "indigo", "plum"];

export function OverviewPage() {
  const { data, loading, error, reload } = useApi<Overview>("/api/overview", {
    pollMs: 8000,
  });
  const player = usePlayer();
  const [actions, setActions] = useState<ActionItem[]>([]);

  useEffect(() => {
    document.title = "工作台 · 声册";
  }, []);
  useRefreshEvent(reload);
  useEffect(() => {
    if (data) setActions(data.actions);
  }, [data]);

  const handleActionChanged = (action: ActionItem, done: boolean) => {
    setActions((current) => {
      if (done) return current.filter((item) => item.id !== action.id);
      if (current.some((item) => item.id === action.id)) return current;
      return [action, ...current];
    });
  };

  if (loading && !data) {
    return (
      <div className="page page--home">
        <PageHead title="工作台" description="正在打开今天的档案。" />
        <div className="stat-grid">
          {Array.from({ length: 4 }).map((_, index) => (
            <div className="stat-card stat-card--skeleton" key={index} />
          ))}
        </div>
        <div className="home-grid">
          <div className="panel home-latest">
            <SkeletonRows count={2} />
          </div>
          <div className="panel home-tasks">
            <SkeletonRows count={3} />
          </div>
        </div>
      </div>
    );
  }

  if (error && !data) {
    return (
      <div className="page page--home">
        <PageHead title="工作台" description="没能读到档案。" />
        <EmptyState
          title="服务器暂时没有回应"
          action={
            <button type="button" className="btn btn--primary" onClick={reload}>
              再试一次
            </button>
          }
        >
          <p>{error}</p>
        </EmptyState>
      </div>
    );
  }

  if (!data) return null;

  const latest = data.latest;
  const now = new Date();
  const latestActive = latest ? player.isCurrent(latest.id) : false;
  const latestProgress =
    latest && latestActive ? progressFor(player.time, player.duration || latest.duration || 0) : 0;
  const openActions = Math.max(
    0,
    data.open_actions_total - (data.actions.length - actions.length)
  );
  const maxCategory = Math.max(1, ...data.categories.map((item) => item.count));
  const onboarding = data.total_recordings === 0 && actions.length === 0;

  const seekLatest = (time: number) => {
    if (!latest) return;
    if (!latestActive) {
      player.play(
        {
          id: latest.id,
          title: latest.title,
          kind: latest.kind,
          src: latest.audio_url || `/api/recordings/${latest.id}/audio`,
          duration: latest.duration,
          contact: latest.contact,
          waveform: latest.waveform || [],
        },
        time
      );
    } else {
      player.seek(time);
    }
  };

  return (
    <div className="page page--home">
      <PageHead
        title="工作台"
        description={
          <span className="page-head__meta">
            <span>
              {formatMonthDay(now)} {weekdayName(now)}
            </span>
            <span>{data.today_count ? `今天收录 ${data.today_count} 段` : "今天还没有新录音"}</span>
            {data.processing > 0 ? (
              <span className="text-amber">正在整理 {data.processing} 个文件</span>
            ) : null}
          </span>
        }
      />

      <div className="stat-grid">
        <div className="stat-card">
          <span className="stat-card__icon">
            <WaveformIcon size={18} aria-hidden="true" />
          </span>
          <span className="stat-card__label">今日收录</span>
          <strong className="stat-card__value">
            {data.today_count}
            <small>段</small>
          </strong>
          <span className="stat-card__hint">手机上传和手动上传的文件</span>
        </div>
        <div className="stat-card">
          <span className="stat-card__icon">
            <FileAudio size={18} aria-hidden="true" />
          </span>
          <span className="stat-card__label">录音总数</span>
          <strong className="stat-card__value">
            {data.total_recordings}
            <small>段</small>
          </strong>
          <span className="stat-card__hint">已按场景分类和整理</span>
        </div>
        <div className="stat-card">
          <span className="stat-card__icon">
            <CheckSquare size={18} aria-hidden="true" />
          </span>
          <span className="stat-card__label">待办</span>
          <strong className="stat-card__value">
            {openActions}
            <small>件</small>
          </strong>
          <span className="stat-card__hint">由你从录音里手动添加</span>
        </div>
        <div className={cx("stat-card", data.failed > 0 && "stat-card--alert")}>
          <span className="stat-card__icon">
            <Clock size={18} aria-hidden="true" />
          </span>
          <span className="stat-card__label">正在处理</span>
          <strong className="stat-card__value">
            {data.processing}
            <small>个</small>
          </strong>
          <span className="stat-card__hint">
            {data.failed > 0
              ? `${data.failed} 个处理失败，去运行状态查看`
              : data.processing > 0
                ? "后台队列正在处理"
                : "队列空闲，等待新文件"}
          </span>
        </div>
      </div>

      {onboarding ? (
        <section className="panel home-onboarding">
          <span className="home-onboarding__icon">
            <WaveformIcon size={26} aria-hidden="true" />
          </span>
          <div>
            <h2>把听过的，收好。</h2>
            <p>
              连接手机后，新的通话录音和语音备忘会自动进来；也可以先手动上传一段。系统会按场景整理，
              你只在听过之后决定把哪些话记成待办。
            </p>
          </div>
          <div className="home-onboarding__actions">
            <Link to="/setup" className="btn btn--primary">
              接入手机
            </Link>
            <Link to="/recordings" className="btn btn--secondary">
              去上传录音
            </Link>
          </div>
        </section>
      ) : (
        <div className="home-grid">
          <section className="panel home-latest">
            <div className="panel__head">
              <div>
                <h2 className="panel__title">继续收听</h2>
                <p className="panel__sub">最近整理好的一段录音</p>
              </div>
              <Link to="/recordings" className="panel__link">
                全部录音
                <ArrowRight size={14} aria-hidden="true" />
              </Link>
            </div>
            {latest ? (
              <div className="latest">
                <div className="latest__top">
                  <div className="latest__meta">
                    <Avatar
                      contact={latest.contact}
                      name={latest.contact?.name || "我"}
                      size="sm"
                    />
                    <span>{latest.contact?.name || (latest.kind === "voice" ? "单人录音" : "未识别联系人")}</span>
                    {latest.category ? <Tag tone="amber">{latest.category}</Tag> : null}
                    <span className="mono">{formatDateTime(latest.recorded_at)}</span>
                  </div>
                  <span className="latest__duration mono">{formatDuration(latest.duration)}</span>
                </div>
                <h3 className="latest__title">{latest.title}</h3>
                <p className="latest__summary">{latest.summary || "这段录音还没有摘要。"}</p>
                <div className="latest__player">
                  <PlayButton recording={latest} size="lg" />
                  <Waveform
                    peaks={latest.waveform}
                    progress={latestProgress}
                    currentTime={latestActive ? player.time : 0}
                    duration={latest.duration || 0}
                    onSeek={seekLatest}
                    bars={70}
                    height={48}
                  />
                  <Link
                    to={`/recordings/${latest.id}`}
                    className="btn btn--secondary btn--small latest__open"
                  >
                    打开对话
                    <ArrowRight size={14} aria-hidden="true" />
                  </Link>
                </div>
              </div>
            ) : (
              <div className="home-empty">
                <WaveformIcon size={22} aria-hidden="true" />
                <strong>还没有可播放的录音</strong>
                <p>新的文件正在整理，完成后会出现在这里。</p>
                <Link to="/recordings" className="btn btn--secondary btn--small">
                  查看录音
                </Link>
              </div>
            )}
          </section>

          <section className="panel home-tasks">
            <div className="panel__head">
              <div>
                <h2 className="panel__title">待办</h2>
                <p className="panel__sub">
                  {openActions ? `${openActions} 件等你确认` : "由你从录音里添加"}
                </p>
              </div>
              <Link to="/actions" className="panel__link">
                全部
                <ArrowRight size={14} aria-hidden="true" />
              </Link>
            </div>
            {actions.length ? (
              <div className="home-task-list">
                {actions.slice(0, 3).map((action) => (
                  <ActionRow
                    key={action.id}
                    action={action}
                    onChanged={handleActionChanged}
                    compact
                  />
                ))}
              </div>
            ) : (
              <div className="home-empty">
                <CheckSquare size={22} aria-hidden="true" />
                <strong>还没有待办</strong>
                <p>打开一段录音，在对话里选择一句话点“+ 待办”，这里才会出现。系统不会自动替你决定。</p>
                <Link to="/recordings" className="btn btn--secondary btn--small">
                  去录音里添加
                </Link>
              </div>
            )}
          </section>

          <section className="panel home-categories">
            <div className="panel__head">
              <div>
                <h2 className="panel__title">录音分类</h2>
                <p className="panel__sub">按场景整理，点击查看对应录音</p>
              </div>
              <Link to="/recordings" className="panel__link">
                全部录音
                <ArrowRight size={14} aria-hidden="true" />
              </Link>
            </div>
            {data.categories.length ? (
              <div className="category-grid">
                {data.categories.map((category, index) => (
                  <Link
                    key={category.name}
                    to={`/recordings?category=${encodeURIComponent(category.name)}`}
                    className="category-card"
                  >
                    <span
                      className={cx(
                        "category-card__dot",
                        `category-card__dot--${CATEGORY_TONES[index % CATEGORY_TONES.length]}`
                      )}
                      aria-hidden="true"
                    />
                    <span className="category-card__name">{category.name}</span>
                    <span className="category-card__count mono">{category.count}</span>
                    <span className="category-card__bar" aria-hidden="true">
                      <i style={{ width: `${Math.max(6, (category.count / maxCategory) * 100)}%` }} />
                    </span>
                  </Link>
                ))}
              </div>
            ) : (
              <div className="home-empty">
                <WaveformIcon size={22} aria-hidden="true" />
                <strong>还没有分类</strong>
                <p>上传录音后，这里会显示电话通话、微信语音、微信视频等场景数量。</p>
              </div>
            )}
          </section>
        </div>
      )}

      <p className="page-footnote">
        自动整理可能有误，重要事项请以原话为准。
        {data.processing > 0 ? (
          <StatusPill status="processing" label="处理中" stageLabel="正在整理" />
        ) : null}
      </p>
    </div>
  );
}
