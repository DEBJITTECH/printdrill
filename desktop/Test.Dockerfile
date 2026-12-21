FROM python:3.13-slim
WORKDIR /tests
COPY requirements.txt dev.txt ./
RUN pip install --no-cache-dir -r dev.txt
COPY app.py index.html test_app.py ./
USER 10001:10001
CMD ["python","-m","pytest","-q","-p","no:cacheprovider"]
