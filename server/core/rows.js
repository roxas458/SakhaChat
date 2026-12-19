function toNum(row) {
  if (!row) return row;
  const out = {};
  for (const k in row) {
    out[k] = typeof row[k] === 'bigint' ? Number(row[k]) : row[k];
  }
  return out;
}
function toNumArr(rows) { return rows.map(toNum); }


module.exports={toNum,toNumArr};
