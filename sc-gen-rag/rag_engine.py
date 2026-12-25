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
    ("vento", "wind noise filtered"),
    ("chuva", "rain noise crackle dust"),
    ("mar", "ocean waves water noise"),
    ("água", "water waves liquid"),
    ("onda", "waves ocean swell"),
    ("fogo", "fire crackle ember"),
    ("chama", "fire flame crackle"),
    ("sino", "bell metallic klank resonance"),
    ("bronze", "bronze bell metallic inharmonic"),
    ("metálic", "metallic klank ringz fm"),
    ("ferro", "metallic clang ringz"),
    ("vidro", "glass crystal chime bell"),
    ("cristal", "crystal glass shimmer"),
    ("grave", "sub bass low drone"),
    ("profund", "deep sub bass drone"),
    ("trovão", "thunder rumble sub noise"),
    ("tempest", "storm wind thunder rain"),
    ("ruído", "noise white pink brown filtered"),
    ("distorç", "distortion overdrive waveshaper"),
    ("grão", "granular dust texture"),
    ("pássaro", "bird animal chirp"),
    ("floresta", "forest nature birds"),
    ("tambor", "drum percussion rhythm"),
    ("ritmo", "rhythm pattern pbindef percussion"),
    ("pulso", "pulse beat rhythm pbindef"),
    ("corda", "pluck string karplus"),
    ("sopro", "breath wind formant"),
    ("voz", "vocal formant choir"),
    ("eco", "delay echo feedback"),
    ("silêncio", "ambient sparse quiet reverb"),
    ("espaço", "reverb spatial ambient"),
)


def _expand_ptbr_acoustic_query(query_text: str) -> str:
    """Bridge pt-BR literary/improvisatory prompts to English curated SC synthesis KB docs."""
    if not query_text:
        return query_text
    low = query_text.lower()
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
    return f"{query_text} ({' '.join(uniq[:16])})"


import threading

_RAG_QUERY_LOCK = threading.Lock()


def query_index(query_text, sources=None):
    """Query the RAG index (thread-safe for parallel API lanes).

    Args:
        query_text: the search query.
        sources: kept for backward compatibility, ignored.
    """
    with _RAG_QUERY_LOCK:
        return _query_index_unlocked(query_text, sources=sources)


def _query_index_unlocked(query_text, sources=None):
    """Internal unlocked RAG query implementation."""
    global _cached_db
    # Auto-build if store doesn't exist
    if not os.path.exists(config.KNOWLEDGE_DB_PATH):
        print('Index not found, building now.....')
        build_all()

    try:
        expanded = _expand_ptbr_acoustic_query(query_text)
        # Ensure _cached_db is initialized via get_retriever(), then query curated
        # synthesis reference docs explicitly so the 90.5% failsafe-*.scd corpus never
        # drowns out curated ndef-*.scd / pbindef-pbind.scd idioms for pt-BR queries.
        get_retriever()
        k_target = config.RAG_K
        failsafe_names = [
            "failsafe-append.scd",
            "failsafe-compose.scd",
            "failsafe-design.scd",
            "failsafe-generate.scd",
        ]
        curated_k = max(3, k_target - 2)
        try:
            curated = _cached_db.similarity_search(
                expanded,
                k=curated_k,
                filter={"filename": {"$nin": failsafe_names}},
            )
        except Exception:
            curated = []

        rem = max(0, k_target - len(curated))
        general = _cached_db.similarity_search(expanded, k=k_target + len(curated)) if rem > 0 else []
        seen_contents = {d.page_content for d in curated}
        results = list(curated)
        for d in general:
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
            context_str += f"\n--- RETRIEVED {i+1} ({type_}: {src}) ---\n{clean_content}\n"
        
        return context_str
    except Exception as e:
        return f"Retrieval Error: {e}"