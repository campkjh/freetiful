'use client';

/* ─────────────────────────────────────────────────────────────
 * 본문 편집기(TipTap) — 사회자 상세 본문. 글자 크기 · 줄 간격은 앱 상세와 같게 보여 준다.
 *  · 안에서 값을 들고 있고(uncontrolled), 고칠 때마다 조금 모아서 onChange(html, 처음과 다른지) 로 알린다 — 미리보기와 '바뀜' 판단용.
 *    (편집기가 처음 받은 글을 제 방식으로 다듬은 차이는 바뀐 것으로 세지 않는다)
 *  · 사진은 서버에 올린 주소로만 넣는다(본문에 base64 를 박으면 저장 요청이 너무 커진다). 끌어다 놓기 · 붙여넣기도 같다.
 * ──────────────────────────────────────────────────────────── */
import { forwardRef, useCallback, useEffect, useImperativeHandle, useRef, useState, type ReactNode } from 'react';
import { EditorContent, useEditor, type Editor } from '@tiptap/react';
import StarterKit from '@tiptap/starter-kit';
import Link from '@tiptap/extension-link';
import Image from '@tiptap/extension-image';
import Underline from '@tiptap/extension-underline';
import TextAlign from '@tiptap/extension-text-align';
import TextStyle from '@tiptap/extension-text-style';
import Color from '@tiptap/extension-color';
import Placeholder from '@tiptap/extension-placeholder';
import { AlignCenter, AlignLeft, AlignRight, Bold, Code, Heading1, Heading2, Heading3, Image as ImageIcon, Italic, Link as LinkIcon, List, ListOrdered, Minus, Quote, Redo2, Strikethrough, Underline as UnderlineIcon, Undo2 } from 'lucide-react';
import toast from 'react-hot-toast';
import { useAuthStore } from '@/lib/store/auth.store';
import { Hb, Input, Sk } from './bits';

export interface RichEditorHandle {
  /** 지금 본문 HTML */
  getHTML: () => string;
  /** 밖에서 본문을 바꿔 넣기(저장한 뒤 · 되돌린 뒤) — onChange 는 안 불린다 */
  setHTML: (html: string) => void;
}

const COLORS: [string, string][] = [['#000000', '검정'], ['#6B7280', '회색'], ['#3180F7', '파랑'], ['#22C55E', '초록'], ['#F59E0B', '주황'], ['#EF4444', '빨강'], ['#EC4899', '분홍'], ['#8B5CF6', '보라']];
const clean = (html: string) => (html === '<p></p>' ? '' : html);

async function upload(file: File): Promise<string> {
  const token = useAuthStore.getState().accessToken;
  const key = localStorage.getItem('admin-key') || '';
  const body = new FormData();
  body.append('file', file);
  const res = await fetch('/api/v1/admin/editor-images', { method: 'POST', headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}), ...(key ? { 'x-admin-key': key } : {}) }, body });
  if (!res.ok) throw new Error(`사진을 올리지 못했어요 (${res.status})`);
  const json = (await res.json()) as { url?: string };
  if (!json?.url) throw new Error('사진 주소를 받지 못했어요');
  return json.url;
}

function Tool({ on, disabled, onClick, label, children }: { on?: boolean; disabled?: boolean; onClick: () => void; label: string; children: ReactNode }) {
  return <button type="button" title={label} aria-label={label} aria-pressed={on} disabled={disabled} className={on ? 'on' : ''} onMouseDown={(e) => e.preventDefault()} onClick={onClick}>{children}</button>;
}

export const RichEditor = forwardRef<RichEditorHandle, { defaultValue?: string; placeholder?: string; onChange?: (html: string, changed: boolean) => void }>(function RichEditor({ defaultValue = '', placeholder = '본문을 써 주세요', onChange }, ref) {
  const tell = useRef(onChange);
  tell.current = onChange;
  const timer = useRef(0);
  const base = useRef('');
  const file = useRef<HTMLInputElement>(null);
  const [up, setUp] = useState(false);
  const [link, setLink] = useState<string | null>(null);
  const here = useRef<Editor | null>(null);

  const addImages = useCallback(async (files: File[]) => {
    const list = files.filter((f) => f.type.startsWith('image/'));
    if (!list.length) return;
    setUp(true);
    try {
      for (const f of list) { const src = await upload(f); here.current?.chain().focus().setImage({ src }).run(); }
    } catch (e) { toast.error((e as Error)?.message || '사진을 올리지 못했어요'); } finally { setUp(false); }
  }, []);

  const editor = useEditor({
    immediatelyRender: false,
    extensions: [
      StarterKit.configure({ heading: { levels: [1, 2, 3] }, codeBlock: false }),
      Underline,
      Link.configure({ openOnClick: false, HTMLAttributes: { rel: 'noopener noreferrer', target: '_blank' } }),
      Image.configure({ inline: false, HTMLAttributes: { class: 'rounded-lg my-3' } }),
      TextAlign.configure({ types: ['heading', 'paragraph'] }),
      TextStyle,
      Color,
      Placeholder.configure({ placeholder }),
    ],
    content: defaultValue,
    editorProps: {
      attributes: { class: 'ad3-doc', 'aria-label': '본문', spellcheck: 'false' },
      handleDrop: (_v, e) => { const f = Array.from((e as DragEvent).dataTransfer?.files || []); if (!f.some((x) => x.type.startsWith('image/'))) return false; e.preventDefault(); void addImages(f); return true; },
      handlePaste: (_v, e) => { const f = Array.from(e.clipboardData?.files || []); if (!f.some((x) => x.type.startsWith('image/'))) return false; e.preventDefault(); void addImages(f); return true; },
    },
    onCreate: ({ editor: ed }) => { base.current = clean(ed.getHTML()); },
    onUpdate: ({ editor: ed }) => { window.clearTimeout(timer.current); timer.current = window.setTimeout(() => { const html = clean(ed.getHTML()); tell.current?.(html, html !== base.current); }, 220); },
  });
  here.current = editor;
  useEffect(() => () => window.clearTimeout(timer.current), []);

  useImperativeHandle(ref, () => ({
    getHTML: () => (editor ? clean(editor.getHTML()) : defaultValue),
    setHTML: (html) => { if (!editor) return; window.clearTimeout(timer.current); if (clean(editor.getHTML()) !== (html || '')) editor.commands.setContent(html || '', false); base.current = clean(editor.getHTML()); },
  }), [editor, defaultValue]);

  if (!editor) return <div className="ad3-editor"><Sk h={44} /><Sk h={320} style={{ marginTop: 14 }} /></div>;
  const run = () => editor.chain().focus();
  const saveLink = () => {
    const url = (link || '').trim();
    if (!url || url === 'https://') run().extendMarkRange('link').unsetLink().run();
    else run().extendMarkRange('link').setLink({ href: /^(https?:|mailto:|tel:)/i.test(url) ? url : `https://${url}` }).run();
    setLink(null);
  };
  return (
    <div className="ad3-editor">
      <div className="tools" role="toolbar" aria-label="글 꾸미기">
        <span>
          <Tool label="큰 제목" on={editor.isActive('heading', { level: 1 })} onClick={() => run().toggleHeading({ level: 1 }).run()}><Heading1 size={17} /></Tool>
          <Tool label="중간 제목" on={editor.isActive('heading', { level: 2 })} onClick={() => run().toggleHeading({ level: 2 }).run()}><Heading2 size={17} /></Tool>
          <Tool label="작은 제목" on={editor.isActive('heading', { level: 3 })} onClick={() => run().toggleHeading({ level: 3 }).run()}><Heading3 size={17} /></Tool>
        </span>
        <span>
          <Tool label="굵게 ⌘B" on={editor.isActive('bold')} onClick={() => run().toggleBold().run()}><Bold size={16} /></Tool>
          <Tool label="기울이기 ⌘I" on={editor.isActive('italic')} onClick={() => run().toggleItalic().run()}><Italic size={16} /></Tool>
          <Tool label="밑줄 ⌘U" on={editor.isActive('underline')} onClick={() => run().toggleUnderline().run()}><UnderlineIcon size={16} /></Tool>
          <Tool label="가운뎃줄" on={editor.isActive('strike')} onClick={() => run().toggleStrike().run()}><Strikethrough size={16} /></Tool>
        </span>
        <span>
          {COLORS.map(([c, name]) => <button key={c} type="button" className="color" title={`글자색 ${name}`} aria-label={`글자색 ${name}`} aria-pressed={editor.isActive('textStyle', { color: c })} style={{ ['--c' as string]: c }} onMouseDown={(e) => e.preventDefault()} onClick={() => (editor.isActive('textStyle', { color: c }) ? run().unsetColor().run() : run().setColor(c).run())} />)}
        </span>
        <span>
          <Tool label="왼쪽 맞춤" on={editor.isActive({ textAlign: 'left' })} onClick={() => run().setTextAlign('left').run()}><AlignLeft size={16} /></Tool>
          <Tool label="가운데 맞춤" on={editor.isActive({ textAlign: 'center' })} onClick={() => run().setTextAlign('center').run()}><AlignCenter size={16} /></Tool>
          <Tool label="오른쪽 맞춤" on={editor.isActive({ textAlign: 'right' })} onClick={() => run().setTextAlign('right').run()}><AlignRight size={16} /></Tool>
        </span>
        <span>
          <Tool label="점 목록" on={editor.isActive('bulletList')} onClick={() => run().toggleBulletList().run()}><List size={16} /></Tool>
          <Tool label="번호 목록" on={editor.isActive('orderedList')} onClick={() => run().toggleOrderedList().run()}><ListOrdered size={16} /></Tool>
          <Tool label="인용" on={editor.isActive('blockquote')} onClick={() => run().toggleBlockquote().run()}><Quote size={16} /></Tool>
          <Tool label="코드 글씨" on={editor.isActive('code')} onClick={() => run().toggleCode().run()}><Code size={16} /></Tool>
          <Tool label="가로줄" onClick={() => run().setHorizontalRule().run()}><Minus size={16} /></Tool>
        </span>
        <span>
          <Tool label="링크" on={editor.isActive('link') || link != null} onClick={() => setLink((v) => (v == null ? editor.getAttributes('link').href || '' : null))}><LinkIcon size={16} /></Tool>
          <Tool label="사진 넣기" disabled={up} onClick={() => file.current?.click()}>{up ? <span className="ad3-spin sm" /> : <ImageIcon size={16} />}</Tool>
        </span>
        <span>
          <Tool label="실행 취소 ⌘Z" disabled={!editor.can().undo()} onClick={() => run().undo().run()}><Undo2 size={16} /></Tool>
          <Tool label="다시 실행 ⇧⌘Z" disabled={!editor.can().redo()} onClick={() => run().redo().run()}><Redo2 size={16} /></Tool>
        </span>
        <input ref={file} type="file" accept="image/*" multiple hidden onChange={(e) => { void addImages(Array.from(e.target.files || [])); e.target.value = ''; }} />
      </div>
      {link != null && (
        <form className="linkbar ad3-morph" onSubmit={(e) => { e.preventDefault(); saveLink(); }}>
          <Input autoFocus type="text" inputMode="url" value={link} placeholder="https://" aria-label="링크 주소" onChange={(e) => setLink(e.target.value)} onKeyDown={(e) => { if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); setLink(null); } }} />
          <Hb tone="blue" type="submit">{link ? '링크 넣기' : '링크 빼기'}</Hb>
        </form>
      )}
      <div className="page"><EditorContent editor={editor} /></div>
    </div>
  );
});
