import { useEffect, useMemo, useState } from 'react';
import { Check, Clipboard, Download, MessageSquarePlus, Share2, Trash2, X } from 'lucide-react';

interface Annotation {
  id: string;
  pageId: string;
  path: string;
  selector: string;
  targetLabel: string;
  note: string;
  createdAt: string;
  screenshot?: string;
}

interface Marker extends Annotation {
  top: number;
  left: number;
  displayIndex: number;
}

interface Props { pageId: string; }

const storageKey = 'family-plan-feedback-annotations-v1';
const viewportSelector = '__viewport__';

function readAnnotations(): Annotation[] {
  if (typeof window === 'undefined') return [];
  try {
    const parsed = JSON.parse(window.localStorage.getItem(storageKey) ?? '[]');
    if (!Array.isArray(parsed)) return [];
    return parsed.filter((item): item is Annotation =>
      item && typeof item.id === 'string' && typeof item.pageId === 'string' &&
      typeof item.selector === 'string' && typeof item.targetLabel === 'string' &&
      typeof item.note === 'string' && typeof item.createdAt === 'string' &&
      (item.screenshot === undefined || typeof item.screenshot === 'string'));
  } catch { return []; }
}

function selectorFor(element: Element): string {
  if (element.id) return `#${CSS.escape(element.id)}`;
  const parts: string[] = [];
  let current: Element | null = element;
  while (current && current.tagName.toLowerCase() !== 'body') {
    const parent: Element | null = current.parentElement;
    const tag = current.tagName.toLowerCase();
    if (!parent) { parts.unshift(tag); break; }
    const siblings = Array.from(parent.children).filter((child: Element) => child.tagName === current?.tagName);
    const index = siblings.indexOf(current) + 1;
    parts.unshift(`${tag}:nth-of-type(${index})`);
    if (current.id === 'main-content') break;
    current = parent;
  }
  return parts.join(' > ');
}

function labelFor(element: Element): string {
  const labelled = element.getAttribute('aria-label');
  if (labelled) return labelled.slice(0, 90);
  const heading = element.matches('h1,h2,h3') ? element : element.querySelector('h1,h2,h3,summary');
  const text = (heading?.textContent ?? element.textContent ?? '').replace(/\s+/g, ' ').trim();
  return text.slice(0, 90) || element.tagName.toLowerCase();
}

function annotationTarget(start: Element): Element | null {
  if (start.closest('[data-feedback-ui]')) return null;
  return start.closest('[data-feedback-target], article, section, details, nav, header, h1, h2, h3, button, a');
}

export function FeedbackAnnotations({ pageId }: Props) {
  const [annotations, setAnnotations] = useState<Annotation[]>(() => readAnnotations());
  const [panelOpen, setPanelOpen] = useState(false);
  const [selecting, setSelecting] = useState(false);
  const [selected, setSelected] = useState<{ selector: string; targetLabel: string } | null>(null);
  const [note, setNote] = useState('');
  const [status, setStatus] = useState('');
  const [confirmClear, setConfirmClear] = useState(false);
  const [saving, setSaving] = useState(false);
  const [markers, setMarkers] = useState<Marker[]>([]);
  const pageAnnotations = useMemo(() => annotations.filter((item) => item.pageId === pageId), [annotations, pageId]);

  function persist(next: Annotation[]) {
    setAnnotations(next);
    window.localStorage.setItem(storageKey, JSON.stringify(next));
  }

  async function captureTarget(selector: string, number: number): Promise<string | undefined> {
    const isViewport = selector === viewportSelector;
    const target = (isViewport ? document.body : document.querySelector(selector)) as HTMLElement | null;
    if (!target) return;
    try {
      await document.fonts?.ready;
      const { default: html2canvas } = await import('html2canvas-pro');
      const source = await html2canvas(target, {
        backgroundColor: '#ffffff',
        ...(isViewport ? {
          x: window.scrollX,
          y: window.scrollY,
          width: window.innerWidth,
          height: window.innerHeight,
          windowWidth: window.innerWidth,
          windowHeight: window.innerHeight,
          ignoreElements: (element: Element) => Boolean(element.closest('[data-feedback-ui]')),
        } : {}),
        logging: false,
        scale: Math.min(2, window.devicePixelRatio || 1),
        useCORS: true,
      });
      const maxWidth = 1200;
      const scale = Math.min(1, maxWidth / source.width);
      const padding = 18;
      const output = document.createElement('canvas');
      output.width = Math.round(source.width * scale) + padding * 2;
      output.height = Math.round(source.height * scale) + padding * 2;
      const context = output.getContext('2d');
      if (!context) return;
      context.fillStyle = '#f7f8fc';
      context.fillRect(0, 0, output.width, output.height);
      context.drawImage(source, padding, padding, source.width * scale, source.height * scale);
      const badgeX = output.width - 36;
      const badgeY = 36;
      context.beginPath();
      context.arc(badgeX, badgeY, 20, 0, Math.PI * 2);
      context.fillStyle = '#5e4ee8';
      context.fill();
      context.lineWidth = 3;
      context.strokeStyle = '#ffffff';
      context.stroke();
      context.fillStyle = '#ffffff';
      context.font = '800 17px -apple-system, BlinkMacSystemFont, sans-serif';
      context.textAlign = 'center';
      context.textBaseline = 'middle';
      context.fillText(String(number), badgeX, badgeY + 1);
      return output.toDataURL('image/jpeg', 0.86);
    } catch (error) {
      console.error('Prototype feedback screenshot failed', error);
      return;
    }
  }

  useEffect(() => {
    document.body.classList.toggle('feedback-selecting', selecting);
    if (!selecting) return () => document.body.classList.remove('feedback-selecting');
    function choose(event: Event) {
      const origin = event.target instanceof Element ? event.target : null;
      const target = origin ? annotationTarget(origin) : null;
      if (!target) return;
      event.preventDefault();
      event.stopPropagation();
      setSelected({ selector: selectorFor(target), targetLabel: labelFor(target) });
      setSelecting(false);
      setPanelOpen(false);
      setStatus('');
    }
    function chooseWithKeyboard(event: KeyboardEvent) {
      if (event.key !== 'Enter') return;
      const target = document.activeElement instanceof Element ? annotationTarget(document.activeElement) : null;
      if (!target) return;
      event.preventDefault();
      setSelected({ selector: selectorFor(target), targetLabel: labelFor(target) });
      setSelecting(false);
      setPanelOpen(false);
      setStatus('');
    }
    document.addEventListener('click', choose, true);
    document.addEventListener('keydown', chooseWithKeyboard, true);
    return () => {
      document.body.classList.remove('feedback-selecting');
      document.removeEventListener('click', choose, true);
      document.removeEventListener('keydown', chooseWithKeyboard, true);
    };
  }, [selecting]);

  useEffect(() => {
    function placeMarkers() {
      setMarkers(pageAnnotations.flatMap((annotation) => {
        if (annotation.selector === viewportSelector) return [];
        try {
          const target = document.querySelector(annotation.selector);
          if (!target) return [];
          const rect = target.getBoundingClientRect();
          return [{ ...annotation, displayIndex: annotations.findIndex((item) => item.id === annotation.id) + 1, top: rect.top + window.scrollY + 8, left: Math.max(8, Math.min(window.innerWidth - 52, rect.right + window.scrollX - 42)) }];
        } catch { return []; }
      }));
    }
    placeMarkers();
    window.addEventListener('resize', placeMarkers);
    window.addEventListener('scroll', placeMarkers, { passive: true });
    return () => { window.removeEventListener('resize', placeMarkers); window.removeEventListener('scroll', placeMarkers); };
  }, [annotations, pageAnnotations]);

  async function save() {
    if (!selected || !note.trim()) { setStatus('Write a short note before saving.'); return; }
    setSaving(true);
    setStatus('Saving note and screenshot…');
    const screenshot = await captureTarget(selected.selector, annotations.length + 1);
    const next: Annotation = {
      id: crypto.randomUUID(), pageId, path: window.location.pathname,
      selector: selected.selector, targetLabel: selected.targetLabel,
      note: note.trim(), createdAt: new Date().toISOString(), screenshot,
    };
    try {
      persist([...annotations, next]);
    } catch {
      delete next.screenshot;
      persist([...annotations, next]);
    }
    setSaving(false); setSelected(null); setNote(''); setPanelOpen(true);
    setStatus(screenshot ? 'Feedback saved with a screenshot. Tap Share feedback to send both.' : 'Feedback saved without a screenshot. Take a device screenshot, then share both.');
  }

  function remove(id: string) {
    persist(annotations.filter((item) => item.id !== id));
    setStatus('Feedback note removed.');
  }

  function focusAnnotation(annotation: Annotation) {
    setPanelOpen(false);
    if (annotation.selector === viewportSelector) {
      window.scrollTo({ top: 0, behavior: 'smooth' });
      return;
    }
    try {
      const target = document.querySelector(annotation.selector) as HTMLElement | null;
      target?.scrollIntoView({ behavior: 'smooth', block: 'center' });
      target?.focus({ preventScroll: true });
    } catch { /* The page may have changed since the note was made. */ }
  }

  async function copyFeedback() {
    const text = annotations.map((item, index) => `${index + 1}. ${item.path} — ${item.targetLabel}\n${item.note}`).join('\n\n');
    await navigator.clipboard.writeText(text || 'No prototype feedback saved.');
    setStatus('Feedback copied. Paste it into a message to share it.');
  }

  async function shareFeedback() {
    const text = annotations.map((item, index) => `${index + 1}. ${item.path} — ${item.targetLabel}\n${item.note}`).join('\n\n');
    if (!navigator.share) { await copyFeedback(); return; }
    try {
      const files = await Promise.all(annotations.flatMap((item, index) => item.screenshot ? [fetch(item.screenshot).then((response) => response.blob()).then((blob) => new File([blob], `family-plan-feedback-${index + 1}.jpg`, { type: 'image/jpeg' }))] : []));
      const shareData: ShareData = { title: 'Minder prototype feedback', text };
      if (files.length > 0 && navigator.canShare?.({ files })) shareData.files = files;
      await navigator.share(shareData);
      setStatus(shareData.files ? 'Share sheet opened with your notes and screenshots.' : 'Share sheet opened with your notes. Use Download for the screenshots.');
    } catch (error) {
      if (error instanceof DOMException && error.name === 'AbortError') return;
      setStatus('Sharing was unavailable. Use Copy all instead.');
    }
  }

  function downloadFeedback() {
    const portableAnnotations = annotations.map(({ screenshot: _screenshot, ...annotation }) => annotation);
    const blob = new Blob([JSON.stringify({ exportedAt: new Date().toISOString(), annotations: portableAnnotations }, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const anchor = document.createElement('a');
    anchor.href = url; anchor.download = 'family-plan-prototype-feedback.json'; anchor.click();
    URL.revokeObjectURL(url);
    annotations.forEach((annotation, index) => {
      if (!annotation.screenshot) return;
      const image = document.createElement('a');
      image.href = annotation.screenshot;
      image.download = `family-plan-feedback-${index + 1}.jpg`;
      image.click();
    });
    setStatus('Feedback notes and screenshots downloaded.');
  }

  return <aside className="feedback-annotations" data-feedback-ui aria-label="Prototype feedback">
    <div className="feedback-marker-layer" aria-hidden="true">{markers.map((marker) => <span key={marker.id} className="feedback-marker" style={{ top: marker.top, left: marker.left }}>{marker.displayIndex}</span>)}</div>
    {selecting && <div className="feedback-select-banner" role="status"><span>Tap a section to comment on it. Keyboard: focus it, then press Enter.</span><button type="button" onClick={() => setSelecting(false)}><X aria-hidden="true" size={18} />Cancel</button></div>}
    <button type="button" className="feedback-launcher" onClick={() => setPanelOpen(true)} aria-haspopup="dialog"><MessageSquarePlus aria-hidden="true" size={19} /><span>Feedback</span>{annotations.length > 0 && <strong aria-label={`${annotations.length} saved notes`}>{annotations.length}</strong>}</button>
    {panelOpen && <div className="feedback-panel" role="dialog" aria-labelledby="feedback-title">
      <header><div><p>Prototype review</p><h2 id="feedback-title">Feedback notes</h2></div><button type="button" aria-label="Close feedback notes" onClick={() => setPanelOpen(false)}><X aria-hidden="true" /></button></header>
      <p className="feedback-privacy">Saved only in this browser. Do not include real names, addresses, access codes, medical details, or private calendar information.</p>
      <div className="feedback-start-actions">
        <button type="button" className="feedback-overall" onClick={() => { setSelected({ selector: viewportSelector, targetLabel: 'Overall page layout and design' }); setPanelOpen(false); setStatus(''); }}><MessageSquarePlus aria-hidden="true" size={18} />Comment on overall page</button>
        <button type="button" className="feedback-annotate" onClick={() => { setPanelOpen(false); setSelecting(true); }}><MessageSquarePlus aria-hidden="true" size={18} />Comment on a specific section</button>
      </div>
      <div className="feedback-note-list">{annotations.length === 0 ? <p className="feedback-empty">No notes yet. Tap Annotate this screen, then choose what you want to comment on.</p> : annotations.map((annotation, index) => <article key={annotation.id}>{annotation.screenshot && <img className="feedback-screenshot" src={annotation.screenshot} alt={`Screenshot for feedback note ${index + 1}: ${annotation.targetLabel}`} />}<button type="button" className="feedback-note-target" onClick={() => focusAnnotation(annotation)}><span>{index + 1}</span><strong>{annotation.targetLabel}</strong><small>{annotation.path}</small></button><p>{annotation.note}</p><button type="button" className="feedback-remove" onClick={() => remove(annotation.id)}><Trash2 aria-hidden="true" size={16} />Remove</button></article>)}</div>
      {annotations.length > 0 && <div className="feedback-export"><button className="feedback-share" type="button" onClick={shareFeedback}><Share2 aria-hidden="true" size={17} />Share feedback + screenshot</button><button type="button" onClick={copyFeedback}><Clipboard aria-hidden="true" size={17} />Copy all</button><button type="button" onClick={downloadFeedback}><Download aria-hidden="true" size={17} />Download</button>{confirmClear ? <span className="feedback-clear-confirm"><button type="button" onClick={() => { persist([]); setConfirmClear(false); setStatus('All feedback notes cleared.'); }}>Clear all notes</button><button type="button" onClick={() => setConfirmClear(false)}>Keep notes</button></span> : <button type="button" onClick={() => setConfirmClear(true)}>Clear</button>}</div>}
      {status && <p className="feedback-status" role="status"><Check aria-hidden="true" size={17} />{status}</p>}
    </div>}
    {selected && <div className="feedback-composer" role="dialog" aria-labelledby="feedback-composer-title">
      <header><div><p>Commenting on</p><h2 id="feedback-composer-title">{selected.targetLabel}</h2></div><button type="button" aria-label="Cancel feedback note" onClick={() => { setSelected(null); setNote(''); }}><X aria-hidden="true" /></button></header>
      <label htmlFor="feedback-note"><strong>What should change?</strong><textarea id="feedback-note" autoFocus rows={4} value={note} onChange={(event) => { setNote(event.target.value); setStatus(''); }} placeholder="I expected… / I would rather…" /></label>
      <p className="feedback-capture-help">A screenshot will be attached to this note. After saving, tap Share feedback to send both.</p>
      {status && <p className="feedback-error" role="alert">{status}</p>}
      <div><button type="button" className="feedback-save" onClick={save} disabled={saving}>{saving ? 'Attaching screenshot…' : 'Save feedback'}</button><button type="button" onClick={() => { setSelected(null); setNote(''); }} disabled={saving}>Cancel</button></div>
    </div>}
  </aside>;
}
