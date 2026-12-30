'use strict';
const el=(p,tag)=>p.appendChild(document.createElement(tag));
function math(p,text,displayMode=false){
  katex.render(text,p,{displayMode,trust:false,strict:'ignore',throwOnError:true,maxExpand:200,maxSize:12,output:'html'});
}
function code(p,text,lang){
  const pre=el(p,'pre');
  if(hljs.getLanguage(lang))pre.innerHTML=hljs.highlight(text,{language:lang,ignoreIllegals:true}).value;
  else pre.textContent=text;
}
function textNode(p,s){
  for(const piece of s.split(/(\$\$[^$]+\$\$|\$[^$\n]+\$)/)){
    if(piece.startsWith('$') && piece.length>2 && piece.endsWith('$')){
      try{math(el(p,'span'),piece.replace(/^\$+|\$+$/g,''));continue}catch{}
    }
    p.append(piece.replace(/&(amp|lt|gt|quot|#39);/g,(_,key)=>({amp:'&',lt:'<',gt:'>',quot:'"', '#39':"'"}[key])));
  }
}
// Use a fixed set of DOM elements. Never attach clipboard URLs or raw HTML.
function draw(p,tokens,depth=0){
  if(depth>18)return;
  for(const t of tokens){
    const nested=(target,items=t.tokens)=>items?draw(target,items,depth+1):textNode(target,t.text||'');
    switch(t.type){
      case 'heading':nested(el(p,'h2'));break;
      case 'paragraph':nested(el(p,'p'));break;
      case 'strong':case 'em':case 'del':case 'blockquote':nested(el(p,t.type));break;
      case 'link':case 'image':{const a=el(p,'span');a.className='link';nested(a);break}
      case 'list':{const list=el(p,t.ordered?'ol':'ul');for(const item of t.items){const li=el(list,'li');if(item.task)li.append(item.checked?'☑ ':'☐ ');nested(li,item.tokens)}break}
      case 'table':{const table=el(p,'table');for(const [i,row] of [t.header,...t.rows].entries()){const tr=el(table,'tr');for(const c of row)nested(el(tr,i?'td':'th'),c.tokens)}break}
      case 'br':case 'hr':el(p,t.type);break;
      case 'code':code(p,t.text,t.lang||'');break;
      case 'codespan':el(p,'code').textContent=t.text;break;
      case 'html':p.append(t.raw);break;
      case 'space':break;
      default:nested(p);
    }
  }
}
async function render(text,kind,w,h,dark){
  document.body.className=dark?'dark':'';
  const root=document.querySelector('main');
  root.replaceChildren();root.style.width=w+'px';root.style.height=h+'px';
  try{
    const fence=text.trim().match(/^(?:\x60{3}|~~~)(?:latex|tex|math)\s*\n([\s\S]+?)\n(?:\x60{3}|~~~)$/i);
    if(fence){kind='LaTeX';text=fence[1]}
    if(kind==='LaTeX'){
      let s=text.trim();
      if(/\\begin\{(?:[pbBvV]?matrix|cases|array|aligned|gathered|split)\}/.test(s) && !/\\(?:section|begin\{(?:document|table|tabular|equation|align\*?\}|figure))|\$/.test(s)){
        const formula=el(root,'span');
        try{
          math(formula,s,h>=46);void formula.offsetWidth;await document.fonts.ready;
          formula.style.display='inline-block';
          formula.style.zoom=Math.min(1,w/formula.offsetWidth,h/formula.offsetHeight);
          return true;
        }catch{formula.remove()}
      }
      if(/\\(?:documentclass|usepackage|begin|title|author|date|maketitle|part|chapter|section|subsection|subsubsection|paragraph|subparagraph|item|caption|includegraphics|textsuperscript|textsubscript|textsc|sout|uline|fbox|citep|citet|autoref|verb|frametitle|newcommand|renewcommand|providecommand|today|label|bibitem|footnote|textbf|textit|emph|texttt|textsf|textsc|textrm|textcolor|colorbox|href|url|path|cite|ref|eqref|LaTeX|TeX)\b/.test(s)
        || (/\\[([]|\$/.test(s) && !/^(\$\$[^$]+\$\$|\$[^$]+\$|\\\((?:(?!\\\))[\s\S])*\\\)|\\\[(?:(?!\\\])[\s\S])*\\\])$/.test(s)))
        return await documentPreview(root,s,h);
      for(const [a,b] of [['$$','$$'],['$','$'],['\\[','\\]'],['\\(','\\)']]){
        if(s.startsWith(a)&&s.endsWith(b)){s=s.slice(a.length,-b.length);break}
      }
      const eq=el(root,'span');eq.id='eq';
      math(eq,s,h>=46);
      void eq.offsetWidth;await document.fonts.ready;
      const scale=Math.min(1,w/eq.offsetWidth,h/eq.offsetHeight);
      if(scale<0.52)return false;
      eq.style.transform='scale('+scale+')';
    }else if(kind==='Markdown'){
      draw(root,marked.lexer(text,{breaks:true,gfm:true}));
    }else code(root,text,kind.toLowerCase());
    void root.offsetHeight;await document.fonts.ready;
    return root.textContent.trim().length>0;
  }catch{return false}
}
