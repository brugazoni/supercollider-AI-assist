import os
import glob
import shutil
import threading
from langchain_community.document_loaders import TextLoader
from langchain_chroma import Chroma
from langchain_huggingface import HuggingFaceEmbeddings
from langchain_text_splitters import RecursiveCharacterTextSplitter
from langchain_core.documents import Document
import config

_rag_init_lock = threading.Lock()
_cached_embedding_func = None
_cached_db = None


def get_embedding_function():
    """Load and cache the HuggingFace embedding model offline-first.

    Tries `local_files_only=True` first so live concerts on slow or offline venue
    networks never stall on HuggingFace Hub HTTP metadata checks. Falls back to
    online download only if the model is not yet in the local cache.
    """
    global _cached_embedding_func
    if _cached_embedding_func is not None:
        return _cached_embedding_func
    with _rag_init_lock:
        if _cached_embedding_func is not None:
            return _cached_embedding_func
        try:
            _cached_embedding_func = HuggingFaceEmbeddings(
                model_name=config.EMBEDDING_MODEL,
                model_kwargs={"local_files_only": True},
            )
            return _cached_embedding_func
        except Exception:
            # Model not cached locally yet — allow initial online download
            _cached_embedding_func = HuggingFaceEmbeddings(model_name=config.EMBEDDING_MODEL)
            return _cached_embedding_func

def load_documents(folder_path, extension, source_label):
    """Load text files from a folder and tag them with a source label."""
    documents = []
    if not os.path.exists(folder_path):
        return []
    
    files = glob.glob(os.path.join(folder_path, "**", f"*.{extension}"), recursive=True)
    print(f"    - Found {len(files)} {source_label} files.")

    for file_path in files:
        fname = os.path.basename(file_path)
        if fname.lower().startswith("dirty-"):
            continue
        try:
            loader = TextLoader(file_path, encoding='utf-8')
            raw_docs = loader.load()

            for doc in raw_docs:
                doc.metadata["source"] = source_label
                doc.metadata["filename"] = fname
                if fname.startswith("failsafe-") and fname.endswith(".scd"):
                    doc.metadata["use_case"] = fname[len("failsafe-"):-len(".scd")]
                elif fname.startswith("auto-") and fname.endswith("-rag.scd"):
                    doc.metadata["use_case"] = fname[len("auto-"):-len("-rag.scd")]
                documents.append(doc)
            
        except Exception:
            pass
    
    return documents


def _chunk_documents(raw_docs):
    """Split raw documents into semantic chunks."""
    text_splitter = RecursiveCharacterTextSplitter(
        chunk_size=4000,
        chunk_overlap=400,
        separators=["\n\n", "\n", "{", "(", ";"]
    )
    return text_splitter.split_documents(raw_docs)


def _embed_and_store(chunks, db_path):
    """Embed chunks and persist them to a ChromaDB directory."""
    embedding_func = get_embedding_function()

    batch_size = 100
    total = len(chunks)
    db = None
    for start in range(0, total, batch_size):
        end = min(start + batch_size, total)
        batch = chunks[start:end]
        print(f"   embedding batch {start // batch_size + 1}/{(total + batch_size - 1) // batch_size}  "
              f"(chunks {start + 1}–{end}/{total})", end="\r")
        if start == 0:
            db = Chroma.from_documents(
                documents=batch,
                embedding=embedding_func,
                persist_directory=db_path,
            )
        else:
            db.add_documents(batch)

    print(f"\n   index saved to {db_path}")
    return db


def build_knowledge_base_index():
    """Build the vector store for knowledge_base/ (.scd files)."""
    global _cached_db
    _cached_db = None
    print("\n--- [rag] building knowledge-base index ---")
    if os.path.exists(config.KNOWLEDGE_DB_PATH):
        shutil.rmtree(config.KNOWLEDGE_DB_PATH)

    raw_docs = load_documents(config.CONTEXT_FOLDER, "scd", "knowledge-base")

    if not raw_docs:
        raise RuntimeError("No knowledge-base documents found in '{}'. Add .scd files to the knowledge_base folder.".format(config.CONTEXT_FOLDER))

    chunks = _chunk_documents(raw_docs)
    print(f"Created {len(chunks)} knowledge-base chunks.")

    print(" - embedding vectors...")
    _embed_and_store(chunks, config.KNOWLEDGE_DB_PATH)


def build_all():
    """Build the knowledge base vector store."""
    build_knowledge_base_index()


def count_chunks_for_text(text: str, metadata: dict = None) -> int:
    """Deterministically count how many ChromaDB chunks a text block produces."""
    if not text or not text.strip():
        return 0
    doc = Document(page_content=text, metadata=metadata or {})
    return len(_chunk_documents([doc]))


def ingest_documents_incrementally(raw_docs: list[Document]) -> int:
    """Embed and append new Document objects to the existing ChromaDB store
    without wiping or re-embedding existing knowledge base files.
    If the vector DB does not exist yet, builds the full index instead.
    Returns the number of chunks added.
    """
    global _cached_db
    if not raw_docs:
        return 0

    if not os.path.exists(config.KNOWLEDGE_DB_PATH):
        build_knowledge_base_index()
        return len(_chunk_documents(raw_docs))

    chunks = _chunk_documents(raw_docs)
    if not chunks:
        return 0

    embedding_func = get_embedding_function()
    db = Chroma(persist_directory=config.KNOWLEDGE_DB_PATH, embedding_function=embedding_func)
    batch_size = 100
    for start in range(0, len(chunks), batch_size):
        end = min(start + batch_size, len(chunks))
        db.add_documents(chunks[start:end])

    _cached_db = None
    return len(chunks)


def get_retriever(mode_filter: str = None):
    """Returns a callable(query) that performs vector retrieval from the knowledge base."""
    global _cached_db
    embedding_func = get_embedding_function()

    db_path = config.KNOWLEDGE_DB_PATH
    if not db_path or not os.path.exists(db_path):
        raise ValueError(f"Knowledge base not found at '{db_path}'. Run the build scripts first.")

    if _cached_db is None:
        _cached_db = Chroma(persist_directory=db_path, embedding_function=embedding_func)

    search_kwargs = {"k": config.RAG_K}
    if mode_filter:
        search_kwargs["filter"] = {"filename": f"failsafe-{mode_filter}.scd"}

    retriever = _cached_db.as_retriever(search_kwargs=search_kwargs)

    def retrieve(query):
        return retriever.invoke(query)[:config.RAG_K]

    return retrieve


def get_ranked_failsafe_docs(query: str, mode: str, k: int = 25):
    """Return top-k semantically ranked chunks from failsafe-<mode>.scd for instant RAG triggers.

    Expands pt-BR acoustic hints before querying ChromaDB so Portuguese improvisatory prompts
    match English/bilingual SuperCollider KB sections accurately.
    """
    global _cached_db
    if not query or not query.strip():
        return []
    if mode not in ("append", "compose", "design", "generate"):
        return []

    db_path = config.KNOWLEDGE_DB_PATH
    if not db_path or not os.path.exists(db_path):
        return []

    embedding_func = get_embedding_function()
    if _cached_db is None:
        _cached_db = Chroma(persist_directory=db_path, embedding_function=embedding_func)

    expanded = _expand_ptbr_acoustic_query(query.strip())
    try:
        return _cached_db.similarity_search(
            expanded,
            k=max(1, int(k)),
            filter={"filename": f"failsafe-{mode}.scd"},
        ) or []
    except Exception:
        return []


_PTBR_ACOUSTIC_HINTS = (
    # Intersemiotic / Conceptual / Literary / Scientific Bridges (Anti-Literalism)
    ("epigenet", "gendyn stochastic demand duty mutation breakpoint"),
    ("metila", "gendyn stochastic mantissa mask erosion mutation"),
    ("dna", "demand duty dseq gendyn stochastic sequence"),
    ("genoma", "gendyn stochastic mutation granular"),
    ("ferment", "microsound granular pulsar dust formant"),
    ("castanh", "microsound granular pulsar formant crackle"),
    ("celula", "microsound granular pulsar dust swarm"),
    ("guerra", "chaos lorenz henon dialectic feedback bifurcation"),
    ("conflit", "ecosystemic feedback dialectic localin localout chaos"),
    ("crueldad", "dialectic feedback chaos latoocarfian fold waveshaping"),
    ("virtud", "ecosystemic homeostasis feedback spectral harmonic"),
    ("sorte", "markov pfsm pbeta pcauchy chaos bifurcation"),
    ("fortuna", "markov pfsm stochastic gendyn bohlen pierce"),
    ("infortun", "chaos henon latoocarfian crackle fracture"),
    ("moviment", "topographic rotate2 pseg demand continuous trajectory"),
    ("acrilic", "spectral fft conformal scramble prism shimmer"),
    ("tela", "topographic spectral fft conformal smear"),
    ("prisma", "spectral fft conformal bin scramble diffraction"),
    ("nuvem", "spectral fft magsmear microsound granular cloud"),
    ("neblina", "spectral fft diffuser magsmear microsound"),
    ("escarlat", "west coast fold pmosc freqshift waveshaping"),
    ("fuzil", "physical waveguide spring tball inharmonic metallic"),
    ("torre", "physical waveguide dynklank ringz topographic space"),
    ("relogio", "demand duty tduty microseq tball spring clockwork"),
    ("labirint", "markov pfsm bohlen pierce waveguide feedback"),
    ("memoria", "ecosystemic feedback localin spectral freeze stasis"),
    ("incertez", "stochastic gendyn pbeta pcauchy spectral freeze"),
    ("palavr", "pulsar formant demand microseq speech"),
    ("poema", "markov pfsm pulsar formant spectral overtone"),
    ("vinho", "microsound pulsar formant topographic warmth"),
    ("peonia", "spectral overtone just intonation microsound"),
    ("orgao", "formant blip spectral overtone waveguide pipe"),
    ("acorde", "spectral overtone just intonation bohlen pierce splay"),
    ("expansiv", "topographic rotate2 spectral conformal splay"),
    ("atonal", "chaos bifurcation gendyn inharmonic dynklank bohlen pierce"),
    ("percuss", "chaos bifurcation tball spring demand tduty"),
    ("faisca", "fold mantissa mask latch crackle impulse"),
    # Classic Acoustic / Physical Bridges
    ("vento", "wind noise filtered topographic"),
    ("chuva", "microsound dust crackle granular"),
    ("mar", "ocean waves spectral smear feedback"),
    ("agua", "water waves pulsar formant"),
    ("onda", "waves ocean swell pseg"),
    ("fogo", "fire crackle ember chaos"),
    ("chama", "fire flame crackle fold"),
    ("sino", "bell metallic dynklank ringz inharmonic"),
    ("bronze", "bronze bell metallic inharmonic dynklank"),
    ("metalic", "metallic dynklank ringz pmosc fold"),
    ("ferro", "metallic clang spring tball ringz"),
    ("vidro", "glass crystal spectral conformal bell"),
    ("cristal", "crystal glass spectral scramble shimmer"),
    ("grave", "sub bass gendyn low drone"),
    ("profund", "deep sub bass ecosystemic drone"),
    ("trovao", "thunder chaos lorenz tectonic gendyn"),
    ("tempest", "storm chaos lorenz bifurcation"),
    ("ruido", "noise crackle chaos lorenz"),
    ("distorc", "distortion fold wrap mantissa waveshaper"),
    ("grao", "granular microsound grainfm pulsar"),
    ("passar", "bird animal chirp pulsar formant"),
    ("florest", "forest ecosystemic granular birds"),
    ("tambor", "drum percussion tball chaos rhythm"),
    ("ritmo", "rhythm pattern demand tduty pfsm polymeter"),
    ("pulso", "pulse demand duty tduty pulsar"),
    ("corda", "pluck string waveguide karplus"),
    ("sopro", "breath wind formant waveguide"),
    ("voz", "vocal formant pulsar choir"),
    ("eco", "delay echo freqshift feedback"),
    ("silenc", "ambient sparse spectral freeze quiet"),
    ("espac", "topographic rotate2 spatial allpass"),
)

AVANT_GARDE_PARADIGM_FILES = (
    "ndef-stochastic-gendyn.scd",
    "ndef-chaos-nonlinear.scd",
    "ndef-ecosystemic-feedback.scd",
    "ndef-spectral-fft.scd",
    "ndef-microsound-pulsar.scd",
    "ndef-demand-microseq.scd",
    "ndef-physical-waveguide.scd",
    "ndef-waveshaping-phase.scd",
    "patterns-avant-garde.scd",
    "fx-nonstandard-spatial.scd",
)


def _expand_ptbr_acoustic_query(query_text: str) -> str:
    """Bridge pt-BR literary/improvisatory prompts to English curated SC synthesis KB docs."""
    if not query_text:
        return query_text
    import unicodedata
    low = unicodedata.normalize("NFKD", query_text.lower()).encode("ascii", "ignore").decode("ascii")
    hints = []
    for stem, eng in _PTBR_ACOUSTIC_HINTS:
        if stem in low:
            hints.append(eng)
    if not hints:
        return query_text
    # Deduplicate tokens while keeping query compact
    seen = set()
    uniq = []
    for tok in " ".join(hints).split():
        if tok not in seen:
            seen.add(tok)
            uniq.append(tok)
    return f"{query_text} ({' '.join(uniq[:20])})"


import threading

_RAG_QUERY_LOCK = threading.Lock()


def query_index(query_text, sources=None, avoid_paradigms=None):
    """Query the RAG index (thread-safe for parallel API lanes).

    Uses curated-only MMR diversity retrieval + Oblique Paradigm injection while
    quarantining `failsafe-*.scd` to zero-latency instant triggers (`get_ranked_failsafe_docs`),
    preventing recursive RAG mode collapse toward generic `SinOsc + RLPF` patches.
    """
    with _RAG_QUERY_LOCK:
        return _query_index_unlocked(query_text, sources=sources, avoid_paradigms=avoid_paradigms)


def _query_index_unlocked(query_text, sources=None, avoid_paradigms=None):
    """Internal unlocked divergent RAG query implementation."""
    global _cached_db
    # Auto-build if store doesn't exist
    if not os.path.exists(config.KNOWLEDGE_DB_PATH):
        print('Index not found, building now.....')
        build_all()

    try:
        import hashlib
        expanded = _expand_ptbr_acoustic_query(query_text)
        get_retriever()
        k_target = config.RAG_K
        failsafe_names = [
            "failsafe-append.scd",
            "failsafe-compose.scd",
            "failsafe-design.scd",
            "failsafe-generate.scd",
        ]
        curated_filter = {"filename": {"$nin": failsafe_names}}

        # Reserve 1 slot for an Oblique Avant-Garde Paradigm when k_target >= 4
        mmr_k = max(1, k_target - 1) if k_target >= 4 else k_target
        curated = []
        try:
            if hasattr(_cached_db, "max_marginal_relevance_search"):
                curated = _cached_db.max_marginal_relevance_search(
                    expanded,
                    k=mmr_k,
                    fetch_k=max(16, k_target * 4),
                    lambda_mult=0.55,
                    filter=curated_filter,
                )
            else:
                curated = _cached_db.similarity_search(
                    expanded,
                    k=mmr_k,
                    filter=curated_filter,
                )
        except Exception:
            try:
                curated = _cached_db.similarity_search(
                    expanded,
                    k=mmr_k,
                    filter=curated_filter,
                )
            except Exception:
                curated = []

        seen_contents = {d.page_content for d in curated}
        seen_files = {d.metadata.get("filename", "") for d in curated}
        results = list(curated)

        # Oblique Paradigm Injection: pull 1 unrepresented avant-garde synthesis module
        # (inspired by Eno's Oblique Strategies) to counter LLM homogenization.
        if len(results) < k_target:
            avoid_set = set(avoid_paradigms or [])
            candidate_files = [
                f for f in AVANT_GARDE_PARADIGM_FILES
                if f not in seen_files and f not in avoid_set
            ] or list(AVANT_GARDE_PARADIGM_FILES)
            digest = int(hashlib.sha256((query_text or "").encode("utf-8", errors="ignore")).hexdigest()[:8], 16)
            oblique_file = candidate_files[digest % len(candidate_files)]
            try:
                oblique_docs = _cached_db.similarity_search(
                    expanded,
                    k=1,
                    filter={"filename": oblique_file},
                )
                for od in oblique_docs:
                    if od.page_content not in seen_contents:
                        seen_contents.add(od.page_content)
                        results.append(od)
            except Exception:
                pass

        # Backfill only from curated docs (never failsafe-*.scd) if still short of k_target
        if len(results) < k_target:
            try:
                backfill = _cached_db.similarity_search(
                    expanded,
                    k=k_target + len(results),
                    filter=curated_filter,
                )
            except Exception:
                backfill = []
            for d in backfill:
                if len(results) >= k_target:
                    break
                if d.page_content not in seen_contents:
                    seen_contents.add(d.page_content)
                    results.append(d)

        context_str = ""

        for i, doc in enumerate(results):
            src = doc.metadata.get("filename", "unknown")
            type_ = doc.metadata.get("source", "unknown")
            clean_content = doc.page_content
            tag = "OBLIQUE PARADIGM" if (i == len(results) - 1 and src in AVANT_GARDE_PARADIGM_FILES and src not in seen_files) else f"RETRIEVED {i+1}"
            context_str += f"\n--- {tag} ({type_}: {src}) ---\n{clean_content}\n"
        
        return context_str
    except Exception as e:
        return f"Retrieval Error: {e}"