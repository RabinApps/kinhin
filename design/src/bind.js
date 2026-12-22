// Binds the design variables the page scripts write as raw values: text size and family, frame radius and spacing.
// Headless: `openpencil eval design/kinhin-app.fig --stdin --write < design/src/bind.js`
// In the app: `openpencil tool call eval --args '{"code":"<this file>"}'`.
// `openpencil.bindVariable` is the editor's own binding call: `node.setBoundVariable` does not survive a headless save.
const sizeVar = { 12: 'type/caption', 13: 'type/body', 15: 'type/heading', 17: 'type/title', 22: 'type/display' };
const radVar = { 2: 'radius/2', 4: 'radius/4', 6: 'radius/6', 8: 'radius/8', 12: 'radius/12' };
const spVar = { 2: 'space/2', 4: 'space/4', 8: 'space/8', 12: 'space/12', 16: 'space/16', 20: 'space/20', 24: 'space/24' };
const famVar = { 'SF Pro Text': 'font/text', 'SF Pro Display': 'font/display' };
const vars = await figma.variables.getLocalVariablesAsync();
const byName = {};
for (const v of vars) byName[v.name] = v;
const st = { text: 0, radius: 0, space: 0, font: 0, miss: 0, err: 0 };
function* walk(node) {
  yield node;
  for (const child of node.children || []) yield* walk(child);
}
function bind(node, field, name) {
  const variable = byName[name];
  if (!variable) return false;
  openpencil.bindVariable(node, field, variable);
  return true;
}
for (const page of figma.root.children) {
  for (const n of walk(page)) {
    try {
      if (n.type === 'TEXT') {
        if (bind(n, 'fontSize', sizeVar[Math.round(n.fontSize)])) st.text++;
        else st.miss++;
        const family = (n.fontName && n.fontName.family) || n.fontFamily;
        if (bind(n, 'fontFamily', famVar[family])) st.font++;
      } else if (n.type === 'FRAME') {
        if (typeof n.cornerRadius === 'number' && n.cornerRadius > 0) {
          bind(n, 'cornerRadius', radVar[n.cornerRadius]);
          if (radVar[n.cornerRadius]) st.radius++;
        }
        if (n.layoutMode && n.layoutMode !== 'NONE') {
          for (const p of ['itemSpacing', 'paddingLeft', 'paddingRight', 'paddingTop', 'paddingBottom']) {
            if (bind(n, p, spVar[n[p]])) st.space++;
          }
        }
      }
    } catch (e) {
      st.err++;
    }
  }
}
return st;
