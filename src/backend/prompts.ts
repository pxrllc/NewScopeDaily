import { Article } from './types';

// Shared prompt builders so the production batch (Gemini) and the model
// comparison tool (src/tools/compare-models.ts) always send identical prompts.

export const CATEGORY_JA_MAP: { [key: string]: string } = {
    "Politics": "政治",
    "Conflict": "紛争",
    "Economy": "経済",
    "Society": "社会",
    "Science": "科学",
    "Environment": "環境",
    "Disaster": "災害",
    "Sports": "スポーツ",
    "Entertainment": "エンタメ"
};

export function buildEnrichPrompt(articles: Article[]): string {
    return `
You are a news classifier and translator. Format your response ONLY as a JSON array.
Input is a list of news articles. For EACH article, return an object with:
1. "id": logic to match input (use the provided ID).
2. "country": ISO 3166-1 alpha-2 code of the PRIMARY location. Use "XX" if global/unknown. INFER from content, do not just rely on source country.
3. "category": One of [Politics, Conflict, Economy, Society, Science, Environment, Disaster, Sports, Entertainment].
4. "importanceScore": Integer 0-100.
5. "titleJa": Japanese translation of the title. MUST be in Japanese.
6. "summary": Japanese summary of the content (~100 chars). Use "summary" key.

Input JSON:
${JSON.stringify(articles.map(a => ({ id: a.id, title: a.title, description: a.description, source: a.source })))}
      `;
}

export function buildSummaryPrompt(articles: Article[], type: 'world' | 'regional', date: string, focusRegion?: string): string {
    const context = type === 'world'
        ? `Summarize the top global news stories for ${date}.`
        : `Summarize news with a specific focus on ${focusRegion} for ${date}. Prioritize stories from this region.`;

    const articlesText = articles.map(a =>
        `- [${a.source}] ${a.title} (${a.country}) Link: ${a.url} : ${a.description}`
    ).join('\n');

    // Output length used to swing 2x day to day (2026-12-03 was half the usual),
    // so the amounts below are explicit. But they are upper bounds with a
    // "no padding" rule: "exactly 5 topics / 4-6 perspectives" made Gemini
    // stuff unrelated stories under one heading and build a topic from a
    // single source (all WTO). The template is in Japanese with valid bold
    // markup: Gemini copies it literally, and the old "** 概要:**" (space
    // after **) rendered as raw asterisks and the headings came out in English.
    const [y, m, d] = date.split('-');
    const heading = type === 'world'
        ? `${y}年${Number(m)}月${Number(d)}日 世界のニュース`
        : `${y}年${Number(m)}月${Number(d)}日 地域ニュース：${focusRegion}`;

    return `
You are a news editor acting as a bridge between the world and Japan.
${context}

Input Data:
${articlesText}

Requirements:
1. Select the 5 most important topics (4 if there are not 5 strong ones). A topic is ONE story or tightly connected set of events; never group unrelated stories under a broad heading, and the heading must describe only what the topic's articles actually cover.
2. For each topic:
   - Write a Japanese overview (概要) of 3-4 sentences covering what happened, the background, and why it matters.
   - List up to 5 perspectives (各国の視点), aiming for 3-5. Include ONLY articles that directly cover the same story; never pad with loosely related articles. Prefer different outlets and countries/regions; do not build a topic whose perspectives all come from a single source. Each description is 1-2 Japanese sentences on that outlet's angle.
   - Cover a spread of regions across the topics, including Africa, Latin America and Asia when they have significant stories, not just the US/Europe/Middle East.
3. Add a "その他の主なニュース" section at the bottom with about 10 other notable stories not used above, one line each in Japanese, each with its link.
4. **IMPORTANT**: For perspective links, you MUST use the provided Link URL exactly.
5. Accuracy: state only facts present in the input data; do not add details (dates, places, outcomes such as extraditions) that the input does not say. Write people, places, organizations and terms in their standard Japanese forms (e.g. Fort Hood = フォートフッド, Paris Saint-Germain = パリ・サンジェルマン, assault-style rifle = アサルトライフル型の銃); if unsure, keep the original spelling.
   Write ALL headings and text in Japanese (source names and original article titles stay as given).
6. In the format below, <...> marks a placeholder: replace it including the angle brackets. Follow the format exactly, including the markdown. Bold is written as **text** with no spaces inside the asterisks.

Format:
# ${heading}

## トップトピック

### 1. <トピックの見出し>
**概要:**
<概要 3-4文>

**各国の視点:**
- **<媒体名>**: "[<記事の原題>](<URL>)" - <その媒体の切り口 1-2文>

(### 2. ～ ### 5. も同じ形式)

---

## その他の主なニュース
- **<媒体名>**: "[<記事の原題>](<URL>)" - <1文の説明>
`;
}
