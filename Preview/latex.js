'use strict';
// Bounded structural preview. No TeX execution, file access or network loads.
function groupAt(s,p,open='{',close='}'){
  while(/\s/.test(s[p]||''))p++;
  if(s[p]!==open)return null;
  let k=p+1,n=1;
  for(;k<s.length;k++){
    if(s[k]==='\\'){k++;continue}
    if(s[k]===open)n++;
    if(s[k]===close && !--n)return [s.slice(p+1,k),k+1];
  }
  return null;
}
function texMath(parent,expr,block,ctx){
  const node=el(parent,block?'div':'span');
  if(block)node.className='displayMath';
  try{
    if(++ctx.math>100)throw Error();
    katex.render(expr,node,{trust:false,strict:'ignore',output:'html',displayMode:block,
      maxExpand:200,maxSize:12,throwOnError:true,macros:{...ctx.macros}});
  }catch{node.textContent=expr;node.className='rawTeX'}
}
function texTable(parent,env,source,ctx,depth){
  let src=source.trim();
  if(/^(tabularx|tabular\*)$/.test(env)){
    const width=groupAt(src,0);if(!width)return false;
    src=src.slice(width[1]).trim();
  }
  src=src.replace(/^\[[tbc]\]\s*/,'');
  const spec=groupAt(src,0);if(!spec)return false;
  const pattern=spec[0].replace(/\s/g,'').replace(/\*\{(\d+)\}\{([lcrX|]+)\}/g,
    (_,n,x)=>x.length*Number(n)<=40?x.repeat(Number(n)):'?')
    .replace(/(?:[pmb]\{[^{}]*\}|X)/g,'l').replace(/[@><!]\{[^{}]*\}/g,'');
  if(!/^[lcr|]+$/.test(pattern))return false;
  const align=[],borders=new Set();
  for(const c of pattern)c==='|'?borders.add(align.length):align.push(c);
  if(!align.length||align.length>40)return false;
  const rows=[];let upper=false;
  const body=src.slice(spec[1]).replace(/\\tabularnewline\b/g,'\\\\');
  for(let line of body.split(/\\\\(?:\[[^\]\n]*\])?/)){
    line=line.trim();
    const rule=/^(?:\\(?:hline|toprule|midrule|bottomrule|addlinespace)\b|\\cline\{[\d-]+\})\s*/;
    while(rule.test(line)){
      if(rows.length)rows[rows.length-1].bottom=true;else upper=true;
      line=line.replace(rule,'');
    }
    if(!line)continue;
    if(rows.length>=100){el(parent,"small").textContent="仅预览前 100 行";break;}
    rows.push({cells:line.split(/(?<!\\)&/),bottom:false});
  }
  if(!rows.length)return false;
  const table=el(parent,'table');
  table.style.cssText='font:13px/16px -apple-system;table-layout:fixed;width:100%;overflow-wrap:anywhere';
  const border='1px solid currentColor';
  rows.forEach(({cells,bottom},r)=>{
    const tr=el(table,'tr');let j=0;
    for(let value of cells){
      if(j>=align.length){
        table.replaceWith(Object.assign(document.createElement('pre'),{textContent:'列数不匹配 · 显示源码\n'+body}));
        return;
      }
      const td=el(tr,'td');let col=align[j],span=1;
      const multi=value.trim().match(/^\\multicolumn\{(\d+)\}\{[|]*([lcr])[|]*\}\{([\s\S]*)\}$/);
      if(multi){span=Math.min(align.length-j,Math.max(1,+multi[1]));col=multi[2];value=multi[3];td.colSpan=span}
      td.style.cssText='border:none;padding:'+(ctx.h<rows.length*21+2?'0':'2px')+' 4px';
      td.style.textAlign=({l:'left',c:'center',r:'right'})[col];
      if(!r&&upper)td.style.borderTop=border;
      if(bottom)td.style.borderBottom=border;
      if(borders.has(j))td.style.borderLeft=border;
      j+=span;if(borders.has(j))td.style.borderRight=border;
      texWalk(td,value.trim(),ctx,depth+1);
    }
  });
  return true;
}
const texStyle=new Map(Object.entries({
  textbf:'strong',textit:'em',emph:'em',textsl:'em',texttt:'code',underline:'u',uline:'u',
  sout:'s',textsuperscript:'sup',textsubscript:'sub',textsc:'span',textrm:'span',textsf:'span',
  textnormal:'span',mbox:'span',fbox:'span',footnote:'small',frametitle:'h2',part:'h1',chapter:'h1',section:'h2',
  subsection:'h3',subsubsection:'h4',paragraph:'strong',subparagraph:'strong',caption:'figcaption'
}));
const envNames=new Map(Object.entries({abstract:'摘要',theorem:'定理',lemma:'引理',proof:'证明',corollary:'推论',
  definition:'定义',example:'例',remark:'注',proposition:'命题',algorithm:'算法',thebibliography:'参考文献'}));
function texEnv(parent,env,body,ctx,depth){
  const name=env.replace(/\*$/,'');
  if(['equation','displaymath','math','align','aligned','gather','gathered','multline','split','alignat','flalign','eqnarray','array','cases','matrix','pmatrix','bmatrix','Bmatrix','vmatrix','Vmatrix','smallmatrix','alignedat','darray','subarray'].includes(name)){
    let expr=body.replace(/\\(?:label\{[^{}]*\}|notag\b|nonumber\b)/g,'').trim();
    const wrapper=({equation:'',displaymath:'',math:'',align:'aligned',split:'aligned',flalign:'aligned',gather:'gathered',multline:'gathered',alignat:'alignedat',eqnarray:'aligned'})[name]??name;
    if(wrapper)expr='\\begin{'+wrapper+'}'+expr+'\\end{'+wrapper+'}';
    texMath(parent,expr,true,ctx);return;
  }
  if(['tabular','tabularx','longtable'].includes(name) && texTable(parent,env,body,ctx,depth))return;
  if(['verbatim','lstlisting','minted'].includes(name)){
    const m=body.match(/^\s*(?:\[[^\]]*?language=([\w+#-]+)[^\]]*\]|\{([\w+#-]+)\})/);
    code(parent,m?body.slice(m[0].length).trim():body.trim(),(m?.[1]||m?.[2]||'').toLowerCase());return;
  }
  if(['itemize','enumerate','description'].includes(name)){
    const list=el(parent,name==='enumerate'?'ol':'ul');
    const tokens=/\\(begin|end)\{[^}]+\}|\\item\b(?:\[([^\]]*)\])?/g;
    let level=0,pos=0,target=list;
    for(const m of body.matchAll(tokens)){
      if(m[1]){level+=m[1]==='begin'?1:-1;continue}
      if(level)continue;
      texWalk(target,body.slice(pos,m.index).trim(),ctx,depth+1);
      target=el(list,'li');if(m[2])el(target,'strong').textContent=m[2]+' ';
      pos=m.index+m[0].length;
    }
    texWalk(target,body.slice(pos).trim(),ctx,depth+1);return;
  }
  if(envNames.has(name)||['document','center','quote','quotation','verse','flushright','flushleft','titlepage','figure','table','minipage','frame','block','sloppypar'].includes(name)){
    const panel=el(parent,['quote','quotation','verse'].includes(name)?'blockquote':'div');
    if(name==='frame' || name==='block'){
      const heading=groupAt(body,0);
      if(heading){texWalk(el(panel,'h2'),heading[0],ctx,depth+1);body=body.slice(heading[1])}
    }
    if(name==='center')panel.style.textAlign='center';
    if(name==='flushright')panel.style.textAlign='right';
    if(envNames.has(name))el(panel,'strong').textContent=envNames.get(name)+'  ';
    body=body.trim().replace(/^\[[^\]]*\]/,'');
    if(['thebibliography','minipage'].includes(name))body=body.replace(/^\{[^}]*\}/,'');
    texWalk(panel,body.trim(),ctx,depth+1);return;
  }
  el(parent,'pre').textContent='\\begin{'+env+'}'+body+'\\end{'+env+'}';
}
function texWalk(parent,s,ctx,depth){
  if(depth>16||ctx.tokens>1800){parent.append(s);return}
  let i=0;
  const arg=()=>{const a=groupAt(s,i);if(!a)return null;i=a[1];return a[0]};
  const opt=()=>{const a=groupAt(s,i,'[',']');if(a)i=a[1];return a?.[0]};
  const nested=(node,body)=>texWalk(node,body,ctx,depth+1);
  while(i<s.length){
    if(++ctx.tokens>1800){parent.append(s.slice(i));break}
    const start=i;
    if(s[i]==='%'){const end=s.indexOf('\n',i);i=end<0?s.length:end+1;continue}
    const marker=s.startsWith('$$',i)?'$$':s[i]==='$'?'$':s.startsWith('\\[',i)?'\\[':s.startsWith('\\(',i)?'\\(':'';
    if(marker){
      const close=marker==='\\['?'\\]':marker==='\\('?'\\)':marker;
      let end=s.indexOf(close,i+marker.length);
      while(end>0 && s[end-1]==='\\' && close[0]==='$')end=s.indexOf(close,end+1);
      if(end<0){parent.append(marker);i+=marker.length;continue}
      texMath(parent,s.slice(i+marker.length,end),marker==='$$'||marker==='\\[',ctx);
      i=end+close.length;continue;
    }
    if(s[i]!=='\\'){
      while(i<s.length&&!['\\','$','%'].includes(s[i]))i++;
      const chunks=s.slice(start,i).replace(/~/g,'\u00a0').split(/\n\s*\n/);
      chunks.forEach((piece,n)=>{if(n)el(parent,'br');parent.append(piece.replace(/\n/g,' '))});continue;
    }
    const match=s.slice(i).match(/^\\([A-Za-z]+)\*?/);
    if(!match){
      const c=s[i+1];i+=2;
      if(c==='\\')el(parent,'br');else parent.append(c||'\\');
      continue;
    }
    const cmd=match[1];i+=match[0].length;
    if(cmd==='verb' && s[i] && !/\s/.test(s[i])){
      const end=s.indexOf(s[i],i+1);
      if(end<0)parent.append(match[0]);
      else{el(parent,'code').textContent=s.slice(i+1,end);i=end+1}
    }else if(cmd==='begin'){
      const env=arg();let level=1,found=false;
      const re=/\\(begin|end)\{([^{}]+)\}/g;re.lastIndex=i;
      for(let m;(m=re.exec(s));){
        if(m[2]!==env)continue;
        level+=m[1]==='begin'?1:-1;
        if(!level){texEnv(parent,env,s.slice(i,m.index),ctx,depth);i=re.lastIndex;found=true;break}
      }
      if(!found)parent.append(s.slice(start,i));
    }else if(['documentclass','usepackage','label','bibliographystyle','pagestyle','geometry','vspace','hspace'].includes(cmd)){
      opt();arg();
    }else if(['newcommand','renewcommand','providecommand'].includes(cmd)){
      const name=arg(),n=opt(),value=arg();
      if(/^\\[a-zA-Z]+$/.test(name||'') && value!==null && value.length<=512 && (!n||/^[0-9]$/.test(n)))ctx.macros[name]=value;
      else parent.append(s.slice(start,i));
    }else if(['title','author','date'].includes(cmd)){
      opt();const val=arg();
      if(val!==null){ctx.fields[cmd]=val;if(!ctx.maketitle)nested(el(parent,cmd==='title'?'h1':'div'),val)}
    }else if(cmd==='maketitle'){
      const section=el(parent,'section');section.style.textAlign='center';
      for(const key of ['title','author','date']){
        const value=ctx.fields[key]??(key==='date'?'\\today':'');
        if(!value)continue;
        const line=el(section,'div');line.className=key;nested(line,value);
      }
    }else if(cmd==='today')parent.append(new Intl.DateTimeFormat('zh-CN',{dateStyle:'long'}).format(new Date()));
    else if(cmd==='and')parent.append(' · ');
    else if(cmd==='TeX'||cmd==='LaTeX')texMath(parent,match[0],false,ctx);
    else if(texStyle.has(cmd)){
      opt();const v=arg();if(v===null){parent.append(match[0]);continue}
      const node=el(parent,texStyle.get(cmd));if(cmd==='textsc')node.style.fontVariant='small-caps';
      if(cmd==='fbox')node.style.border='1px solid currentColor';
      nested(node,v);
    }else if(cmd==='textcolor'||cmd==='colorbox'||cmd==='href'){
      const value=arg(),body=arg();if(body===null){parent.append(s.slice(start,i));continue}
      const span=el(parent,'span');
      if(cmd==='href')span.className='link';
      else if(/^[a-z]+$|^#[a-f0-9]{3,8}$/i.test(value))span.style[cmd==='textcolor'?'color':'backgroundColor']=value;
      nested(span,body);
    }else if(cmd==='includegraphics'||cmd==='url'||cmd==='path'){
      opt();const v=arg();el(parent,'code').textContent=(cmd==='includegraphics'?'图片 · ':'')+(v??'');
    }else if(['cite','citep','citet','ref','eqref','autoref','bibitem'].includes(cmd)){
      opt();const ref=arg();el(parent,'span').textContent='['+(ref||'?')+']';
    }else if(['par','newline','linebreak','newpage','clearpage','bigskip','smallskip','medskip'].includes(cmd))el(parent,'br');
    else if(cmd==='centering')parent.style.textAlign='center';
    else if(cmd==='item'){el(parent,'br');parent.append('• ')}
    else if(cmd==='hrule')el(parent,'hr');
    else if(['quad','qquad','enspace'].includes(cmd))parent.append('\u2003');
    else if(!['noindent','indent','protect','relax','raggedright','normalfont'].includes(cmd))parent.append(match[0]);
  }
}
async function documentPreview(root,s,h){
  const ctx={fields:{},macros:{},h,maketitle:/\\maketitle\b/.test(s),tokens:0,math:0};
  // Normalize escaped chat line endings without touching clipboard data.
  s=s.replace(/\r\n?/g,'\n').replace(/\\+[ \t]*(?=\n|$)/g,m=>m.trim().length>1?'\\\\':'');
  s=s.replace(/(^|[^\\])\\(begin|end)\s+\{/g,'$1\\$2{');
  texWalk(root,s,ctx,0);
  void root.offsetWidth;await document.fonts.ready;
  for(const node of root.querySelectorAll('.displayMath')){
    const limit=node.parentElement.clientWidth;
    if(limit>0&&node.scrollWidth>limit)node.style.zoom=Math.max(.55,limit/node.scrollWidth);
  }
  return !!root.textContent.trim() || !!root.querySelector('hr');
}
