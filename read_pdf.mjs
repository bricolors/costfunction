
import { getDocument } from 'pdfjs-dist/legacy/build/pdf.mjs';
import { readFileSync } from 'fs';

const pdfPath = 'C:\\antigravityworks\\costfunction\\축제 전 개발기획서.pdf';
const data = new Uint8Array(readFileSync(pdfPath));

const loadingTask = getDocument({ data });
const pdfDoc = await loadingTask.promise;

let fullText = '';
for (let i = 1; i <= pdfDoc.numPages; i++) {
  const page = await pdfDoc.getPage(i);
  const textContent = await page.getTextContent();
  const pageText = textContent.items.map(item => item.str).join('');
  fullText += `\n--- 페이지 ${i} ---\n${pageText}\n`;
}

console.log(fullText);
